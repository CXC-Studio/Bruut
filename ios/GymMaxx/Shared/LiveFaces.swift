import AppIntents
import SwiftUI
import WidgetKit

// The workout's Live Activity (the Lock Screen banner) and Dynamic Island,
// in the AHEAD style (DESIGN.md "Live Activity and Dynamic Island";
// widgets.html laSet … laEmpty, islX, islC, islMin). Plain views over the
// activity's attributes and state, so the widget extension's
// ActivityConfiguration and the app's screenshot gallery draw the same
// thing. The states and their order are LiveLook.pick's; nothing new is
// in ContentState. Log set never moves: the white bar at the foot, 12 in,
// this lift's sets as a ring round the check. Unbounded for numbers and
// the lift, the system face for the rest.

/// What one face draws: the workout and the state, and its look.
struct LiveFace {
    let name: String
    let start: Date
    let state: WorkoutActivityAttributes.ContentState
    let look: LiveLook

    var s: WorkoutActivityAttributes.ContentState { state }

    var elapsedText: Text {
        if let elapsed = s.pausedElapsed { return Text(WidgetText.duration(elapsed)) }
        return Text(s.trainingStart ?? start, style: .timer)
    }

    var needsApp: Bool { look == .stillTraining && s.controlToken == nil }
    var resumeTitle: String { s.pausedElapsed == nil ? "Resume workout" : "Workout paused" }
    var resumeDetail: String { "\(s.done) of \(s.total) sets logged" }

    var rest: ClosedRange<Date>? {
        guard let a = s.restStarts, let b = s.restEnds, a < b else { return nil }
        return a...b
    }

    /// "2:00": the whole rest.
    var restLength: String? {
        guard let r = rest else { return nil }
        return WidgetText.duration(Int(r.upperBound.timeIntervalSince(r.lowerBound).rounded()))
    }

    /// This lift's sets ticked.
    var liftDone: Int { min(max(0, s.of), s.liftDone ?? max(0, s.set - 1)) }

    var lifts: Int { s.track.map { WorkoutTrack.parse($0).count } ?? 0 }

    /// "Lift 3 of 6", from the track.
    var liftOf: (lift: Int, of: Int)? {
        guard let t = s.track, let p = WorkoutTrack.position(t) else { return nil }
        return (p.lift + 1, p.of)
    }

    /// The whole track, or all done once every set is in and an older
    /// state has none.
    var fullTrack: String {
        if let t = s.track, !t.isEmpty { return t }
        return String(repeating: "d", count: min(max(s.done, 1), 60))
    }

    var glyph: String { s.glyph ?? LiftGlyph.key(for: s.lift) }
}

nonisolated enum LiveInk {
    /// #0B0B0C: the banner.
    static let banner = Color(red: 0.043, green: 0.043, blue: 0.047)
    static let gold = WidgetStyle.gold
    static let green = TileInk.done
    static let quiet = TileInk.quiet
    static let second = TileInk.second
    /// #1D1D20: the lift's glyph tile.
    static let tile = Color(red: 0.114, green: 0.114, blue: 0.125)
    /// #222226: a grey key.
    static let key = Color(red: 0.133, green: 0.133, blue: 0.149)
    /// #2A2A2F: a set still to come on the track.
    static let open = TileInk.widgetOff
    /// #07140C: the check on the green disc.
    static let checkInk = Color(red: 0.027, green: 0.078, blue: 0.047)
}

/// The Live Activity's type.
enum LiveType {
    static func wide(_ text: String, _ size: CGFloat, color: Color = .white, tracking: CGFloat = -0.035) -> some View {
        Text.tight(text, tracking * size)
            .font(TileType.number(size))
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .fixedSize(horizontal: false, vertical: true)
            .frame(height: size)
    }

    static func caps(_ text: String, _ size: CGFloat = 10.5, color: Color = LiveInk.quiet) -> some View {
        Text(text.uppercased())
            .font(.system(size: size, weight: .bold))
            .tracking(size * 0.08)
            .foregroundStyle(color)
            .lineLimit(1)
    }

    static func words(_ text: String, _ size: CGFloat, _ weight: Font.Weight = .medium, color: Color = .white) -> some View {
        Text(text)
            .font(.system(size: size, weight: weight))
            .foregroundStyle(color)
            .lineLimit(1)
    }
}

// MARK: - Pieces

/// The workout's shape: a 4 pt segment per working set, 2 apart within a
/// lift, 4 between lifts; green done, gold a record, white the set you're
/// on, #2A2A2F to come.
struct LiveTrack: View {
    let track: String

    var body: some View {
        Canvas { ctx, size in
            let groups = WorkoutTrack.parse(track)
            let total = groups.reduce(0) { $0 + $1.count }
            guard total > 0 else { return }
            let gaps = CGFloat(max(0, groups.count - 1)) * 4 + CGFloat(max(0, total - groups.count)) * 2
            let seg = max(0.5, (size.width - gaps) / CGFloat(total))
            var x: CGFloat = 0
            for (gi, group) in groups.enumerated() {
                if gi > 0 { x += 4 - 2 }
                for mark in group {
                    let ink: Color = switch mark {
                    case .done: LiveInk.green
                    case .record: LiveInk.gold
                    case .current: .white
                    case .open: LiveInk.open
                    }
                    ctx.fill(Path(CGRect(x: x, y: 0, width: seg, height: size.height)), with: .color(ink))
                    x += seg + 2
                }
            }
        }
        .frame(height: 4)
        .accessibilityHidden(true)
    }
}

/// This lift's sets as a ring round a check (`LOG`'s right end): done
/// segments solid, the rest at 22%, dark ink.
struct LiveSetRing: View {
    let done: Int
    let of: Int

    var body: some View {
        Canvas { ctx, size in
            let n = max(1, of)
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = size.width * 11 / 28
            let ink = WidgetStyle.onPrimary
            for i in 0..<n {
                var p = Path()
                p.addArc(center: c, radius: r, startAngle: .degrees(Double(i) / Double(n) * 360 + 6 - 90),
                         endAngle: .degrees(Double(i + 1) / Double(n) * 360 - 6 - 90), clockwise: false)
                ctx.stroke(p, with: .color(ink.opacity(i < done ? 1 : 0.22)), lineWidth: 2.4)
            }
            let k = size.width / 28
            var check = Path()
            check.move(to: CGPoint(x: 9.6 * k, y: 14.4 * k))
            check.addLine(to: CGPoint(x: 12.4 * k, y: 17.2 * k))
            check.addLine(to: CGPoint(x: 18.2 * k, y: 11 * k))
            ctx.stroke(check, with: .color(ink), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
        }
        .frame(width: 28, height: 28)
        .accessibilityHidden(true)
    }
}

/// The lift's kit as the equipment icons draw it (widgets.html `EQ`):
/// outlines on the 24 pt grid, stroked with round caps. Barbell,
/// dumbbell, a cable stack, bodyweight (LiftGlyph's keys).
nonisolated struct LiftIcon: Shape {
    let name: String

    private static let paths: [String: String] = [
        "barbell": "M1.5 12L3.5 12M20.5 12L22.5 12M9.6 12L14.4 12M4.5 4.5L6.3 4.5L6.3 19.5L4.5 19.5L3.5 18.5L3.5 5.5L4.5 4.5ZM17.7 4.5L19.5 4.5L20.5 5.5L20.5 18.5L19.5 19.5L17.7 19.5L17.7 4.5ZM8.3 8L8.3 16M15.7 8L15.7 16",
        "dumbbell": "M2.595 14.333L4.151 12.778L11.222 19.849L9.667 21.405L7.969 21.405L2.595 16.031L2.595 14.333ZM12.778 4.151L14.333 2.595L16.031 2.595L21.405 7.969L21.405 9.667L19.849 11.222L12.778 4.151ZM6.626 13.131L10.869 17.374M13.131 6.626L17.374 10.869M8.747 15.253L15.253 8.747",
        "stack": "M4.5 21L4.5 4.5L14.5 4.5M3 21L6 21M17 7.5C18.105 7.5 19 6.605 19 5.5C19 4.395 18.105 3.5 17 3.5C15.895 3.5 15 4.395 15 5.5C15 6.605 15.895 7.5 17 7.5ZM19 5.5L19 15.2M19 15.2L15.4 18.5L22.6 18.5Z",
        "body": "M3 3.5L21 3.5M7 3.5L9.6 10.8M17 3.5L14.4 10.8M9.6 10.8L14.4 10.8M12 9C13.105 9 14 8.105 14 7C14 5.895 13.105 5 12 5C10.895 5 10 5.895 10 7C10 8.105 10.895 9 12 9ZM12 10.8L12 16.4M12 16.4L10 21.4M12 16.4L14 21.4",
    ]

    func path(in rect: CGRect) -> Path {
        let k = min(rect.width, rect.height) / 24
        let p = Self.parse(Self.paths[name] ?? Self.paths["barbell"] ?? "")
        return p.applying(CGAffineTransform(scaleX: k, y: k)
            .concatenating(CGAffineTransform(translationX: rect.minX + (rect.width - 24 * k) / 2,
                                             y: rect.minY + (rect.height - 24 * k) / 2)))
    }

    /// An SVG path of absolute M, L, C and Z, as the icons are written.
    static func parse(_ d: String) -> Path {
        var tokens: [String] = []
        var number = ""
        func flush() {
            if !number.isEmpty { tokens.append(number) }
            number = ""
        }
        for ch in d {
            if ch.isLetter {
                flush()
                tokens.append(String(ch))
            } else if ch == " " || ch == "," {
                flush()
            } else if ch == "-" {
                flush()
                number = "-"
            } else {
                number.append(ch)
            }
        }
        flush()
        var p = Path()
        var i = 0
        var command = "M"
        func next() -> CGFloat {
            defer { i += 1 }
            return i < tokens.count ? CGFloat(Double(tokens[i]) ?? 0) : 0
        }
        while i < tokens.count {
            if let c = tokens[i].first, c.isLetter {
                command = tokens[i]
                i += 1
                if command == "Z" {
                    p.closeSubpath()
                    continue
                }
            }
            switch command {
            case "M":
                let x = next(), y = next()
                p.move(to: CGPoint(x: x, y: y))
                command = "L"
            case "L":
                let x = next(), y = next()
                p.addLine(to: CGPoint(x: x, y: y))
            case "C":
                let x1 = next(), y1 = next(), x2 = next(), y2 = next(), x = next(), y = next()
                p.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: x1, y: y1), control2: CGPoint(x: x2, y: y2))
            default:
                i += 1
            }
        }
        return p
    }
}

/// The flag (`FLAG`) on a 14 grid.
nonisolated struct LiveFlag: Shape {
    func path(in r: CGRect) -> Path {
        let k = min(r.width, r.height) / 14
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * k, y: r.minY + y * k) }
        var p = Path()
        p.move(to: pt(3, 13))
        p.addLine(to: pt(3, 1.5))
        p.move(to: pt(3, 2))
        p.addLine(to: pt(10.5, 2))
        p.addLine(to: pt(8.9, 4.6))
        p.addLine(to: pt(10.5, 7))
        p.addLine(to: pt(3, 7))
        return p
    }
}

/// "Log set 2 · 70 × 10": the button's words, the load in Unbounded.
private struct LogWords: View {
    let set: Int
    let load: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Text("Log set \(set)").font(.system(size: 15, weight: .bold)).tracking(-0.15)
            if !load.isEmpty {
                Text("·").font(.system(size: 15, weight: .medium)).opacity(0.55)
                Text(load).font(TileType.number(15)).tracking(-0.035 * 15)
            }
        }
        .foregroundStyle(WidgetStyle.onPrimary)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
}

/// Log set: the white bar, 48 tall, fully rounded; LogSetIntent.
struct LiveLogBar: View {
    let face: LiveFace
    /// The set's ring: empty between lifts (the next lift's first set).
    var ringDone: Int?

    var body: some View {
        Button(intent: LogSetIntent(token: face.s.controlToken)) {
            HStack(spacing: 8) {
                LogWords(set: face.s.set, load: face.s.labeledLoad)
                Spacer(minLength: 4)
                LiveSetRing(done: ringDone ?? face.liftDone, of: face.s.of)
            }
            .padding(.leading, 18)
            .padding(.trailing, 10)
            .frame(height: 48)
            .frame(maxWidth: .infinity)
            .background(WidgetStyle.primary, in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log set \(face.s.set), \(face.s.lift), \(face.s.labeledLoad)")
    }
}

/// Rest over: the same bar grown, in emerald, "UP NOW" in it, the set on
/// the right (motion spec S2: no "rest over" count-up).
struct LiveGoBar: View {
    let face: LiveFace
    var height: CGFloat = 82
    var radius: CGFloat = 24
    var go: CGFloat = 44

    var body: some View {
        Button(intent: LogSetIntent(token: face.s.controlToken)) {
            HStack {
                Text.tight("UP NOW", -0.03 * go)
                    .font(TileType.number(go * 0.6))
                    .foregroundStyle(LiveInk.checkInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 5) {
                    Text("Log set \(face.s.set)").font(.system(size: 15, weight: .bold)).tracking(-0.15)
                    Text(face.s.labeledLoad).font(TileType.number(15)).tracking(-0.035 * 15)
                }
                .foregroundStyle(LiveInk.checkInk)
                .lineLimit(1)
            }
            .padding(.leading, 20)
            .padding(.trailing, 18)
            .frame(height: height)
            .frame(maxWidth: .infinity)
            .background(LiveInk.green, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Up now. Log set \(face.s.set), \(face.s.labeledLoad)")
    }
}

/// Finish, in Log set's place once every set is in.
struct LiveFinishBar: View {
    let token: String?
    var note = true

    var body: some View {
        Button(intent: FinishWorkoutIntent(token: token)) {
            HStack {
                HStack(spacing: 0) {
                    Text("Finish").font(.system(size: 15, weight: .bold))
                    if note {
                        Text(" workout").font(.system(size: 15, weight: .medium)).opacity(0.55)
                    }
                }
                Spacer(minLength: 6)
                LiveFlag()
                    .stroke(WidgetStyle.onPrimary, style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
                    .frame(width: 16, height: 16)
            }
            .foregroundStyle(WidgetStyle.onPrimary)
            .padding(.horizontal, 18)
            .frame(height: 48)
            .frame(maxWidth: .infinity)
            .background(WidgetStyle.primary, in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Finish workout")
    }
}

/// −15, +15 and Skip: quiet keys, 32 tall, white 9%, r10.
struct LiveRestKeys: View {
    let token: String?
    var body: some View {
        HStack(spacing: 6) {
            Button(intent: LessRestIntent(token: token)) { key("−15") }.accessibilityLabel("15 seconds less rest")
            Button(intent: MoreRestIntent(token: token)) { key("+15") }.accessibilityLabel("15 seconds more rest")
            Button(intent: SkipWorkoutRestIntent(token: token)) { key("Skip") }.accessibilityLabel("Skip rest")
        }
        .buttonStyle(.plain)
    }

    private func key(_ t: String) -> some View {
        Text(t)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 11)
            .frame(height: 32)
            .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// A grey key, fully rounded (Keep going, Finish, Open Bruut).
struct LiveGreyKey: View {
    let text: String
    var height: CGFloat = 36
    var padding: CGFloat = 16

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Color.white)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, padding)
            .frame(height: height)
            .background(LiveInk.key, in: .capsule)
    }
}

/// Keep going and Finish. Finish ends the workout here only with every
/// set ticked; otherwise it opens Bruut, which asks first.
struct LiveStillKeys: View {
    let face: LiveFace
    var height: CGFloat = 36
    var padding: CGFloat = 16

    var body: some View {
        HStack(spacing: 8) {
            Button(intent: KeepGoingIntent(token: face.s.controlToken)) { LiveGreyKey(text: "Keep going", height: height, padding: padding) }
                .buttonStyle(.plain)
            if face.s.phase == .allIn {
                Button(intent: FinishWorkoutIntent(token: face.s.controlToken)) { LiveGreyKey(text: "Finish", height: height, padding: padding) }
                    .buttonStyle(.plain)
            } else if let url = URL(string: "bruut://resume") {
                Link(destination: url) { LiveGreyKey(text: "Finish", height: height, padding: padding) }
            }
        }
    }
}

/// A rest countdown on the system's timer, Unbounded.
struct LiveCountdown: View {
    let range: ClosedRange<Date>
    let size: CGFloat
    var width: CGFloat
    var alignment: Alignment = .leading
    var color: Color = .white

    var body: some View {
        Text(timerInterval: range, countsDown: true)
            .font(TileType.number(size))
            .tracking(-0.05 * size)
            .foregroundStyle(color)
            .multilineTextAlignment(alignment == .trailing ? .trailing : (alignment == .center ? .center : .leading))
            .lineLimit(1)
            .frame(width: width, height: size, alignment: alignment)
    }
}

/// The 3 pt drain line, white on white 12%.
struct LiveDrain: View {
    let range: ClosedRange<Date>

    var body: some View {
        ProgressView(timerInterval: range, countsDown: true) {
            EmptyView()
        } currentValueLabel: {
            EmptyView()
        }
        .progressViewStyle(.linear)
        .tint(Color.white)
        .frame(height: 3)
        .accessibilityHidden(true)
    }
}

/// The gold plate (the record's medal), with its shadow.
struct LivePlate: View {
    let size: CGFloat

    var body: some View {
        Image("GoldPlateSmall")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.6), radius: 3, y: 3)
            .accessibilityHidden(true)
    }
}

/// The green disc with the dark check.
struct LiveCheckDisc: View {
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(LiveInk.green)
            FaceCheck()
                .stroke(LiveInk.checkInk, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                .frame(width: size * 0.6, height: size * 0.6)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The red icon mark (Island only, where nothing else names the app).
struct LiveMark: View {
    var height: CGFloat = 14

    var body: some View {
        IconMark()
            .fill(WidgetStyle.red)
            .frame(width: height * IconMark.aspect, height: height)
            .accessibilityLabel("Bruut")
    }
}

/// The finished workout's numbers (`.stat`): 48 min, 20 sets, 6 lifts,
/// 1 record (gold).
struct LiveStats: View {
    let face: LiveFace

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            if let d = face.s.duration { stat("\(max(1, d / 60))", "min") }
            Spacer(minLength: 4)
            stat("\(face.s.done)", face.s.done == 1 ? "set" : "sets")
            if face.lifts > 0 {
                Spacer(minLength: 4)
                stat("\(face.lifts)", face.lifts == 1 ? "lift" : "lifts")
            }
            if let r = face.s.records, r > 0 {
                Spacer(minLength: 4)
                stat("\(r)", r == 1 ? "record" : "records", color: LiveInk.gold)
            }
        }
    }

    private func stat(_ value: String, _ unit: String, color: Color = .white) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value).font(TileType.number(15)).tracking(-0.6).foregroundStyle(color)
            Text(unit).font(.system(size: 12, weight: .medium)).foregroundStyle(LiveInk.quiet)
        }
        .lineLimit(1)
    }
}

// MARK: - Rest (build 29)

/// The rest's head: the time (or "Go"), then the lift and set over the
/// load and the plates a side.
struct LiveRestHead: View {
    let face: LiveFace
    var size: CGFloat = 46

    var body: some View {
        let s = face.s
        HStack(alignment: .center, spacing: 12) {
            if face.look == .go {
                LiveType.wide("Go", size).fixedSize()
                    .accessibilityLabel("Rest over. Go")
            } else if let r = face.rest {
                LiveCountdown(range: r, size: size, width: size * 2.55)
            }
            VStack(alignment: .leading, spacing: 4) {
                LiveType.words("\(s.lift) · set \(s.set) of \(s.of)", 15, .semibold)
                    .minimumScaleFactor(0.75)
                LiveType.words(Self.loadLine(s), 13, color: LiveInk.quiet)
                    .minimumScaleFactor(0.75)
            }
        }
    }

    /// "230 × 6 · 45 + 45 + 2.5 a side".
    static func loadLine(_ s: WorkoutActivityAttributes.ContentState) -> String {
        guard let plates = s.plates, !plates.isEmpty else { return s.load }
        let side = plates.map { $0.truncatingRemainder(dividingBy: 1) == 0 ? String(Int($0)) : String($0) }
            .joined(separator: " + ")
        return "\(s.load) · \(side) a side"
    }
}

/// The 3 pt line under it: draining while resting, full once it's over.
struct LiveRestLine: View {
    let face: LiveFace

    var body: some View {
        if face.look != .go, let r = face.rest {
            LiveDrain(range: r)
        } else {
            Capsule().fill(Color.white).frame(height: 3).accessibilityHidden(true)
        }
    }
}

/// −15 · +15 · Skip · ✓ Log set, 1 : 1 : 1 : 1.25; once rest is over,
/// only the full-width Log set action remains available
/// from the Lock Screen (LogSetIntent).
struct LiveRestButtons: View {
    let face: LiveFace
    let go: Bool
    var height: CGFloat = 40

    var body: some View {
        let token = face.s.controlToken
        GeometryReader { geo in
            let gap: CGFloat = 6
            if go {
                log.frame(width: geo.size.width)
            } else {
                let unit = (geo.size.width - gap * 3) / 4.25
                HStack(spacing: gap) {
                    Button(intent: LessRestIntent(token: token)) { key("−15") }
                        .frame(width: unit)
                        .accessibilityLabel("15 seconds less rest")
                    Button(intent: MoreRestIntent(token: token)) { key("+15") }
                        .frame(width: unit)
                        .accessibilityLabel("15 seconds more rest")
                    Button(intent: SkipWorkoutRestIntent(token: token)) { key("Skip") }
                        .frame(width: unit)
                        .accessibilityLabel("Skip rest")
                    log.frame(width: unit * 1.25)
                }
            }
        }
        .buttonStyle(.plain)
        .frame(height: height)
    }

    private func key(_ t: String) -> some View {
        Text(t)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Color.white)
            .lineLimit(1)
            .frame(maxWidth: .infinity).frame(height: height)
            .background(Color.white.opacity(0.14), in: .capsule)
    }

    private var log: some View {
        Button(intent: LogSetIntent(token: face.s.controlToken)) {
            HStack(spacing: 6) {
                FaceCheck()
                    .stroke(WidgetStyle.onPrimary, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                    .frame(width: 12, height: 12)
                Text("Log set").font(.system(size: 14, weight: .bold))
            }
            .foregroundStyle(WidgetStyle.onPrimary)
            .lineLimit(1).minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity).frame(height: height)
            .background(Color.white, in: .capsule)
        }
        .accessibilityLabel("Log set \(face.s.set), \(face.s.lift), \(face.s.labeledLoad)")
    }
}

/// The island's rest ring: draining white, round.
struct LiveRestRing: View {
    let face: LiveFace
    var size: CGFloat = 24
    var glyph = false

    var body: some View {
        ZStack {
            if face.look == .go {
                Circle().fill(Color.white)
                Text("Go").font(TileType.number(size * 0.36)).foregroundStyle(WidgetStyle.onPrimary)
            } else if let r = face.rest {
                ProgressView(timerInterval: r, countsDown: true) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .progressViewStyle(.circular)
                .tint(Color.white)
                if glyph {
                    Image(systemName: "timer").font(.system(size: size * 0.4, weight: .semibold)).foregroundStyle(Color.white)
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Lock Screen banner

/// The banner: 364 x 160 (128 for the quiet states), the wordmark and the
/// workout's clock at 15, the state above, Log set at the foot.
struct LiveBannerFace: View {
    let face: LiveFace

    static func height(_ look: LiveLook) -> CGFloat {
        look == .stillTraining || look == .empty ? 128 : 160
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack(alignment: .topLeading) {
                header(w)
                section(w, h)
            }
            .frame(width: w, height: h, alignment: .topLeading)
        }
        .frame(height: Self.height(face.look))
    }

    private func header(_ w: CGFloat) -> some View {
        let right: Text = switch face.look {
        case .complete: Text("\(face.name) · Saved")
        case .lastSet: Text("Last set · \(face.elapsedText)")
        case .empty: Text("Workout · \(face.elapsedText)")
        default: Text("\(face.name) · \(face.elapsedText)")
        }
        return ZStack(alignment: .topLeading) {
            FaceWordmark().offset(x: 16, y: 18)
            right
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(LiveInk.quiet)
                .lineLimit(1)
                .multilineTextAlignment(.trailing)
                .frame(width: max(0, w - 16 - 60), alignment: .trailing)
                .offset(x: 60, y: 17)
        }
    }

    @ViewBuilder private func section(_ w: CGFloat, _ h: CGFloat) -> some View {
        let s = face.s
        switch face.look {
        case .setReady, .lastSet:
            ZStack(alignment: .topLeading) {
                HStack(spacing: 10) {
                    LiftIcon(name: face.glyph)
                        .stroke(LiveInk.second, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                        .frame(width: 20, height: 20)
                        .frame(width: 36, height: 36)
                        .background(LiveInk.tile, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    VStack(alignment: .leading, spacing: 5) {
                        LiveType.wide(s.lift, 19)
                        LiveType.caps(face.look == .lastSet ? "Last set · \(s.set) of \(s.of)" : "Set \(s.set) of \(s.of)",
                                      color: .white)
                    }
                }
                .frame(width: max(0, w - 32 - 60), alignment: .leading)
                .offset(x: 16, y: 42)
                VStack(alignment: .trailing, spacing: 4) {
                    HStack(alignment: .lastTextBaseline, spacing: 0) {
                        Text("\(s.done)").font(TileType.number(15)).foregroundStyle(Color.white)
                        Text(" /\(s.total)").font(TileType.number(11)).foregroundStyle(LiveInk.quiet)
                    }
                    LiveType.caps("Sets", 9.5)
                }
                .frame(width: max(0, w - 16), alignment: .trailing)
                .offset(y: 46)
                if let t = s.track {
                    LiveTrack(track: t).frame(width: max(0, w - 32)).offset(x: 16, y: 87)
                }
                LiveLogBar(face: face).frame(width: max(0, w - 24)).offset(x: 12, y: h - 12 - 48)
            }
        case .resting, .nextLift, .go:
            // Build 29 (notes §3.5): the bar in the logger, on the Lock
            // Screen. The time in Unbounded 46 (Go once it's over), the
            // lift and set beside it with the load and plates, the 3 pt
            // line, then −15 · +15 · Skip · ✓ Log set (Go: ✓ Log set).
            let go = face.look == .go
            ZStack(alignment: .topLeading) {
                LiveRestHead(face: face, size: 46)
                    .frame(width: max(0, w - 32), alignment: .leading)
                    .offset(x: 16, y: 40)
                LiveRestLine(face: face)
                    .frame(width: max(0, w - 32)).offset(x: 16, y: 98)
                LiveRestButtons(face: face, go: go, height: 40)
                    .frame(width: max(0, w - 24)).offset(x: 12, y: h - 12 - 40)
            }
        case .record:
            ZStack(alignment: .topLeading) {
                LivePlate(size: 56).offset(x: 10, y: 34)
                VStack(alignment: .leading, spacing: 5) {
                    LiveType.words("New record", 15, .heavy, color: LiveInk.gold)
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Text(s.record ?? "").font(TileType.number(14)).tracking(-0.5).foregroundStyle(Color.white)
                        if let lift = s.recordLift {
                            Text(" · \(lift)").font(.system(size: 13, weight: .semibold)).foregroundStyle(LiveInk.second)
                        }
                    }
                    .lineLimit(1)
                }
                .frame(width: max(0, w - 72 - 80), alignment: .leading)
                .offset(x: 72, y: 42)
                if let r = face.rest {
                    VStack(alignment: .trailing, spacing: 4) {
                        LiveType.caps("Rest", 9.5)
                        LiveCountdown(range: r, size: 18, width: 60, alignment: .trailing)
                    }
                    .frame(width: max(0, w - 16), alignment: .trailing)
                    .offset(y: 44)
                }
                LiveLogBar(face: face).frame(width: max(0, w - 24)).offset(x: 12, y: h - 12 - 48)
            }
        case .allIn:
            ZStack(alignment: .topLeading) {
                LiveType.wide("All \(s.total) sets in", 24).offset(x: 16, y: 40)
                LiveTrack(track: face.fullTrack).frame(width: max(0, w - 32)).offset(x: 16, y: 80)
                LiveFinishBar(token: face.s.controlToken).frame(width: max(0, w - 24)).offset(x: 12, y: h - 12 - 48)
            }
        case .complete:
            ZStack(alignment: .topLeading) {
                HStack(spacing: 7) {
                    LiveCheckDisc(size: 18)
                    LiveType.words("Done", 14, .heavy, color: LiveInk.green)
                    LiveType.words("· \(s.done) of \(s.total) sets", 13, color: LiveInk.quiet)
                }
                .offset(x: 16, y: 40)
                HStack(alignment: .lastTextBaseline, spacing: 8) {
                    Text.tight(s.volume.map { WidgetText.number(Units.whole($0)) } ?? "\(s.done)", -2)
                        .font(TileType.number(40)).foregroundStyle(Color.white)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .fixedSize(horizontal: false, vertical: true)
                    LiveType.words(s.volume == nil ? "sets" : "\(Units.current.symbol) moved", 13.5, color: LiveInk.second)
                }
                .frame(height: 40)
                .offset(x: 15, y: 66)
                LiveStats(face: face).frame(width: max(0, w - 32)).offset(x: 16, y: h - 16 - 16)
            }
        case .stillTraining, .empty:
            let still = face.look == .stillTraining
            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 7) {
                    LiveType.wide(face.needsApp ? face.resumeTitle : still ? "Still training?" : "Add your first lift", 22)
                    if face.needsApp {
                        LiveType.words(face.resumeDetail, 13, color: LiveInk.quiet)
                    } else if still {
                        LiveQuietLine(face: face)
                    } else {
                        LiveType.words("Pick one in Bruut to start logging", 13, color: LiveInk.quiet)
                    }
                }
                .offset(x: 16, y: 42)
                Group {
                    if still && face.s.controlToken != nil {
                        LiveStillKeys(face: face)
                    } else if let url = URL(string: "bruut://resume") {
                        Link(destination: url) { LiveGreyKey(text: "Open Bruut") }
                    }
                }
                .frame(width: max(0, w - 12), height: max(0, h - 12), alignment: .bottomTrailing)
            }
        }
    }
}

/// "No set since 7:12 PM".
struct LiveQuietLine: View {
    let face: LiveFace

    var body: some View {
        Group {
            if let at = face.s.lastLogged {
                Text("No set since \(Text(at, style: .time))")
            } else {
                Text("No change for a while")
            }
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(LiveInk.quiet)
        .lineLimit(1)
    }
}

// MARK: - Dynamic Island, expanded

// The prototype's expanded island (app-v1 lg-stills DI): the mark and the
// workout's clock on the left of the camera, "set 2 of 3" on the right;
// under them the lift in caps over the load, the rest ring beside it, and
// the keys: −15 and +15 while resting, the red LOG SET. Skip rest stays on
// the Lock Screen banner.

/// The island's left, beside the camera: the mark and the workout's clock,
/// or "Done" in green once finished.
struct IslandLeadingFace: View {
    let face: LiveFace

    var body: some View {
        HStack(spacing: 7) {
            LiveMark(height: 13)
            switch face.look {
            case .complete:
                LiveType.words("Done", 13, .semibold, color: LiveInk.green)
            case .stillTraining, .empty:
                EmptyView()
            default:
                face.elapsedText
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .frame(maxWidth: 72, alignment: .leading)
            }
        }
        .frame(maxWidth: 118, alignment: .leading)
    }
}

/// The island's right: where the lift is ("set 2 of 3"), the new best in
/// gold, "Saved".
struct IslandTrailingFace: View {
    let face: LiveFace

    var body: some View {
        Group {
            switch face.look {
            case .record:
                HStack(spacing: 5) {
                    LivePlate(size: 14)
                    LiveType.wide((face.s.record ?? "New best").replacingOccurrences(of: " ", with: ""), 13, color: LiveInk.gold)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("New best" + (face.s.record.map { ", \($0)" } ?? ""))
            case .allIn:
                LiveType.words("\(face.s.done) of \(face.s.total)", 13, .semibold, color: LiveInk.second)
            case .complete:
                LiveType.words("Saved", 13, .semibold, color: LiveInk.quiet)
            case .stillTraining, .empty:
                EmptyView()
            case .nextLift:
                LiveType.words(face.liftOf.map { "lift \($0.lift) of \($0.of)" } ?? "Up next", 13, .semibold, color: LiveInk.second)
            default:
                LiveType.words("set \(face.s.set) of \(face.s.of)", 13, .semibold, color: LiveInk.second)
            }
        }
        .frame(maxWidth: 118, alignment: .trailing)
    }
}

/// The island's lower part.
struct IslandBottomFace: View {
    let face: LiveFace

    var body: some View {
        let s = face.s
        switch face.look {
        case .resting, .nextLift, .go:
            VStack(alignment: .leading, spacing: 10) {
                LiveRestHead(face: face, size: 44)
                LiveRestLine(face: face)
                LiveRestButtons(face: face, go: face.look == .go, height: 38)
            }
            .padding(.horizontal, 20)
        case .setReady, .lastSet, .record:
            VStack(spacing: 10) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        LiveType.caps(caps, 11, color: LiveInk.second)
                        LgrLiveLoad(state: s)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    LgrLiveRing(face: face, size: 50)
                }
                HStack(spacing: 8) {
                    if face.rest != nil && face.look != .go {
                        Button(intent: LessRestIntent(token: s.controlToken)) { LgrLivePill(text: "−15", width: 64) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("15 seconds less rest")
                        Button(intent: MoreRestIntent(token: s.controlToken)) { LgrLivePill(text: "+15", width: 64) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("15 seconds more rest")
                    }
                    LgrLiveLogKey(face: face)
                }
            }
            .padding(.horizontal, 20)
        case .allIn:
            VStack(spacing: 10) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        LiveType.caps("All \(s.done) sets in", 11, color: LiveInk.green)
                        LiveType.wide("Finish when ready", 20)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    LiveCheckDisc(size: 36)
                }
                HStack(spacing: 8) {
                    if let url = URL(string: "bruut://resume") {
                        Link(destination: url) { LgrLivePill(text: "Keep going") }
                    }
                    Button(intent: FinishWorkoutIntent(token: s.controlToken)) { LgrLivePill(text: "FINISH", red: true) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Finish workout")
                }
            }
            .padding(.horizontal, 20)
        case .complete:
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    LiveType.caps(face.name, 11, color: LiveInk.second)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(s.volume.map { WidgetText.number(Units.whole($0)) } ?? "\(s.done)")
                            .font(TileType.number(26)).tracking(-0.8).foregroundStyle(Color.white)
                            .lineLimit(1).minimumScaleFactor(0.6)
                        LiveType.words(s.volume == nil ? "sets" : Units.current.symbol, 14, .semibold, color: LiveInk.second)
                    }
                    LiveType.words(doneLine, 13, .semibold, color: LiveInk.second)
                    if let r = s.records, r > 0 {
                        HStack(spacing: 6) {
                            LivePlate(size: 13)
                            LiveType.words(r == 1 ? "1 new best" : "\(r) new bests", 13, .semibold, color: LiveInk.gold)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                LiveCheckDisc(size: 40)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 4)
        case .stillTraining, .empty:
            let still = face.look == .stillTraining
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 6) {
                    LiveType.wide(face.needsApp ? face.resumeTitle : still ? "Still training?" : "Add your first lift", 22)
                    if face.needsApp {
                        LiveType.words(face.resumeDetail, 13, color: LiveInk.quiet)
                    } else if still {
                        LiveQuietLine(face: face)
                    } else {
                        LiveType.words("Pick one in Bruut", 13, color: LiveInk.quiet)
                    }
                }
                Spacer(minLength: 6)
                if still && face.s.controlToken != nil {
                    LiveStillKeys(face: face, height: 34, padding: 13)
                } else if let url = URL(string: "bruut://resume") {
                    Link(destination: url) { LiveGreyKey(text: "Open Bruut", height: 34, padding: 13) }
                }
            }
            .padding(.leading, 22)
            .padding(.trailing, 14)
            .padding(.bottom, 2)
        }
    }

    /// The caps line over the load.
    private var caps: String {
        let s = face.s
        return switch face.look {
        case .lastSet: "\(s.lift) · last set"
        case .nextLift: "Up next · \(s.lift)"
        default: s.lift
        }
    }

    /// "18 sets · 58 min".
    private var doneLine: String {
        let s = face.s
        let sets = s.done == 1 ? "1 set" : "\(s.done) sets"
        guard let d = s.duration else { return sets }
        return "\(sets) · \(max(1, d / 60)) min"
    }

    /// The expanded island's height in the gallery (islX).
    static func height(_ look: LiveLook) -> CGFloat {
        switch look {
        case .complete: 150
        case .stillTraining, .empty: 132
        default: 160
        }
    }

    /// Its keyline: green for UP NOW and when finished, gold for a record.
    static func keyline(_ look: LiveLook) -> Color? {
        switch look {
        case .go: Color.white
        case .record: LiveInk.gold
        case .complete: LiveInk.green
        default: nil
        }
    }
}

/// "165 lb × 5": the load in Unbounded, the unit small and grey (the same
/// split as `labeledLoad`).
struct LgrLiveLoad: View {
    let state: WorkoutActivityAttributes.ContentState
    var size: CGFloat = 26

    var body: some View {
        let load = state.load
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            if let unit = state.loadUnit, let space = load.firstIndex(of: " ") {
                Text(String(load[..<space])).font(TileType.number(size)).tracking(-0.03 * size)
                Text(" " + unit.symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(LiveInk.second)
                Text(String(load[space...])).font(TileType.number(size)).tracking(-0.03 * size)
            } else {
                Text(load).font(TileType.number(size)).tracking(-0.03 * size)
            }
        }
        .foregroundStyle(Color.white)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(state.labeledLoad)
    }
}

/// The rest ring, 50 across: draining with the time left inside while
/// resting, full and green with UP NOW when rest is over, an empty track
/// with READY otherwise.
struct LgrLiveRing: View {
    let face: LiveFace
    var size: CGFloat = 50

    var body: some View {
        ZStack {
            if face.look == .go {
                Circle().strokeBorder(LiveInk.green, lineWidth: 4)
                VStack(spacing: 2) {
                    LiveType.caps("Up", 9, color: LiveInk.green)
                    LiveType.caps("Now", 9, color: LiveInk.green)
                }
            } else if let r = face.rest {
                ProgressView(timerInterval: r, countsDown: true) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .progressViewStyle(.circular)
                .tint(Color.white)
                LiveCountdown(range: r, size: 13, width: size - 14, alignment: .center)
            } else {
                Circle().strokeBorder(Color.white.opacity(0.16), lineWidth: 4)
                LiveType.caps("Ready", 8)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A grey pill key, 40 tall (−15, +15, Keep going), or the red one.
struct LgrLivePill: View {
    let text: String
    var width: CGFloat?
    var red = false

    var body: some View {
        Text(text)
            .font(.system(size: 15, weight: red ? .heavy : .semibold))
            .tracking(red ? 1.5 : 0)
            .foregroundStyle(red ? WidgetStyle.onPrimary : Color.white)
            .lineLimit(1)
            .frame(width: width, height: 40)
            .frame(maxWidth: width == nil ? CGFloat.infinity : nil)
            .background(red ? WidgetStyle.red : Color.white.opacity(0.14), in: .capsule)
    }
}

/// LOG SET n: the red key, the check before it; LogSetIntent, so it logs
/// without unlocking.
struct LgrLiveLogKey: View {
    let face: LiveFace

    var body: some View {
        Button(intent: LogSetIntent(token: face.s.controlToken)) {
            HStack(spacing: 8) {
                FaceCheck()
                    .stroke(WidgetStyle.onPrimary, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                    .frame(width: 14, height: 14)
                Text("LOG SET \(face.s.set)")
                    .font(.system(size: 15, weight: .heavy))
                    .tracking(1.5)
                    .foregroundStyle(WidgetStyle.onPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(height: 40)
            .frame(maxWidth: .infinity)
            .background(WidgetStyle.red, in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log set \(face.s.set), \(face.s.lift), \(face.s.labeledLoad)")
    }
}

// MARK: - Dynamic Island, compact and minimal

/// This lift's sets as 4 x 14 bars: green done, white current, white 22% to come.
private struct SetBars: View {
    let face: LiveFace
    var width: CGFloat = 4
    var height: CGFloat = 14

    var body: some View {
        let n = min(6, max(1, face.s.of))
        let done = face.look == .allIn ? n : face.liftDone
        HStack(spacing: 2) {
            ForEach(0..<n, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(i < done ? LiveInk.green : (i == done ? Color.white : Color.white.opacity(0.22)))
                    .frame(width: width, height: height)
            }
        }
    }
}

private struct LiveClockGlyph: View {
    var body: some View {
        ZStack {
            Circle().stroke(LiveInk.second, lineWidth: 1.5)
            Path { p in
                p.move(to: CGPoint(x: 7.5, y: 3.5))
                p.addLine(to: CGPoint(x: 7.5, y: 7.5))
                p.addLine(to: CGPoint(x: 9.9, y: 9.1))
            }
            .stroke(LiveInk.second, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
        }
        .frame(width: 15, height: 15)
    }
}

/// The pill's left (`islC`).
struct IslandCompactLeadingFace: View {
    let face: LiveFace

    var body: some View {
        switch face.look {
        case .setReady, .lastSet, .allIn: SetBars(face: face)
        case .resting, .nextLift: LiveRestRing(face: face, size: 22)
        case .go: LiveRestRing(face: face, size: 22).accessibilityLabel("Rest over")
        case .record: LivePlate(size: 22)
        case .complete: LiveCheckDisc(size: 20)
        case .stillTraining: LiveType.words(face.needsApp ? "↗" : "?", 15, .bold, color: LiveInk.quiet)
        case .empty: LiveMark(height: 13)
        }
    }
}

/// The pill's right (`islC`).
struct IslandCompactTrailingFace: View {
    let face: LiveFace

    var body: some View {
        let s = face.s
        Group {
            switch face.look {
            case .setReady:
                ViewThatFits(in: .horizontal) {
                    LiveType.wide(s.labeledLoad.replacingOccurrences(of: " ", with: ""), 15)
                        .fixedSize(horizontal: true, vertical: false)
                    LiveType.wide("Set \(s.set)", 15)
                }
                .accessibilityLabel("Set \(s.set), \(s.labeledLoad)")
            case .lastSet: LiveType.wide("Last", 15)
            case .resting, .nextLift:
                if let r = face.rest { LiveCountdown(range: r, size: 16, width: 50, alignment: .trailing) }
            case .go: LiveType.wide("Set \(s.set)", 15)
            case .record: LiveType.wide((s.record ?? "").replacingOccurrences(of: " ", with: ""), 15, color: LiveInk.gold)
            case .allIn: LiveType.wide("\(s.done)/\(s.total)", 15)
            case .complete: LiveType.wide(s.duration.map { "\(max(1, $0 / 60))m" } ?? "Saved", 15)
            case .stillTraining:
                if !face.needsApp, let at = s.lastLogged {
                    // Drawn when the activity goes stale, 45 minutes on: "45m".
                    LiveType.wide("\(max(0, Int(Date.now.timeIntervalSince(at) / 60)))m", 15, color: LiveInk.quiet)
                } else {
                    LiveType.wide("\(s.done)/\(s.total)", 15, color: LiveInk.quiet)
                }
            case .empty:
                face.elapsedText
                    .font(TileType.number(13))
                    .foregroundStyle(LiveInk.quiet)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 52, alignment: .trailing)
            }
        }
        .frame(maxWidth: 64, alignment: .trailing)
    }
}

/// The 37 pt bubble (`islMin`).
struct IslandMinimalFace: View {
    let face: LiveFace

    var body: some View {
        switch face.look {
        case .setReady, .lastSet: SetBars(face: face, width: 3.5, height: 13)
        case .resting, .nextLift: LiveRestRing(face: face, size: 27, glyph: true)
        case .go: LiveRestRing(face: face, size: 27).accessibilityLabel("Rest over")
        case .record: LivePlate(size: 24)
        case .allIn, .complete: LiveCheckDisc(size: 22)
        case .stillTraining: LiveType.words(face.needsApp ? "↗" : "?", 15, .bold, color: LiveInk.quiet)
        case .empty: LiveMark(height: 12)
        }
    }
}
