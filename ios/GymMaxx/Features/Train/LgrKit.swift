import SwiftUI

// The logger's own pieces in the Bruut look (mockups/app-v1, src/lg-view.js
// and motion-spec.txt S1, S2, S10): the set tick, the header's bar that
// fills as you train, the number pad, the docked panel and its Next line.
// Colours, type and springs come from BruutTokens; nothing here glows.

/// The logger's measures (the prototype's LM and COLS at the standard
/// size; the small iPhone takes the same, its columns still fit 375 pt).
enum LgrLook {
    /// The page's side margin.
    static let gutter: CGFloat = 20
    /// A set row.
    static let row: CGFloat = 56
    /// A weight or reps box, and the tick, are this tall.
    static let box: CGFloat = 46
    /// A box's and the tick's corner.
    static let corner: CGFloat = 13
    /// Set numbers in a row.
    static let number: CGFloat = 20
    /// The open, not-next tick's outline: a cool white at 20%.
    static let quietOutline = Color(red: 196 / 255, green: 220 / 255, blue: 244 / 255).opacity(0.20)
    /// Words on a logged (emerald) row that aren't the numbers.
    static let onGreenQuiet = Color(red: 5 / 255, green: 35 / 255, blue: 15 / 255).opacity(0.72)
}

// MARK: - The tick

/// A set's tick (motion spec S1): an outlined box until the set is in,
/// brighter on the set that's next; then emerald with a dark tick that
/// draws on. A record's tick is the same: the medal in the set column says
/// it. Under Reduce Motion the logged look fades in.
struct LgrTick: View {
    let done: Bool
    let next: Bool
    var side: CGFloat = LgrLook.box
    /// The next set's box breathes once when its rest runs out (S2).
    var breathe: Int = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var swell = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: LgrLook.corner, style: .continuous)
        let still = reduceMotion || Motion.uiTesting
        ZStack {
            shape.fill(BruutColor.green)
                .scaleEffect(done || still ? 1 : 0.4)
                .opacity(done ? 1 : 0)
            CheckGlyph()
                .stroke(next ? BruutColor.text : BruutColor.grey2,
                        style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                .frame(width: side * 0.5, height: side * 0.5)
                .opacity(done ? 0 : 1)
            CheckGlyph()
                .trim(from: 0, to: done || still ? 1 : 0)
                .stroke(BruutColor.onGreen, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                .frame(width: side * 0.5, height: side * 0.5)
                .opacity(done ? 1 : 0)
        }
        .frame(width: side, height: side)
        .overlay {
            if !done {
                shape.strokeBorder(next ? BruutColor.text.opacity(0.62) : LgrLook.quietOutline, lineWidth: 1.5)
                    .allowsHitTesting(false)
            }
        }
        .scaleEffect(swell ? 1.12 : 1)
        .animation(BruutSpring.pick(BruutSpring.confirm, reduceMotion: reduceMotion), value: done)
        .onChange(of: breathe) { _, _ in
            guard !still, next, !done else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(120))
                withAnimation(.easeOut(duration: 0.21)) { swell = true }
                try? await Task.sleep(for: .milliseconds(210))
                withAnimation(.easeIn(duration: 0.21)) { swell = false }
            }
        }
    }
}

// MARK: - The bar filling

/// The header's small barbell (motion spec S10): every finished set adds a
/// plate, left then right, from the collars out; the newest slides 8 pt in
/// from the outside on the seat spring. Every set in: the plates turn
/// emerald. VoiceOver reads "N of M sets on the bar".
struct LgrBarFill: View {
    let done: Int
    let total: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let g = LgrBarGeometry(total: total)
        let all = total > 0 && done >= total
        ZStack(alignment: .topLeading) {
            LgrBarRods(geometry: g).fill(BruutColor.grey3)
            LgrBarCollars(geometry: g).fill(BruutColor.grey2)
            LgrBarPlates(geometry: g, filled: Double(min(done, g.slots)))
                .fill(all ? BruutColor.green : BruutColor.text)
                .animation(BruutSpring.pick(BruutSpring.seat, reduceMotion: reduceMotion), value: done)
        }
        .frame(width: g.width, height: LgrBarGeometry.height)
        .accessibilityElement()
        .accessibilityLabel("\(done) of \(total) sets on the bar")
    }
}

/// Where the mini barbell's parts go (the prototype's PLATES()).
nonisolated struct LgrBarGeometry: Equatable {
    static let height: CGFloat = 26
    let slots: Int
    let plateWidth: CGFloat
    let pitch: CGFloat
    let sleeve: CGFloat
    let width: CGFloat

    init(total: Int) {
        let tot = max(2, min(total, 60))
        slots = tot
        let perSide = (tot + 1) / 2
        plateWidth = tot > 20 ? 1.6 : 2
        pitch = plateWidth + 0.8
        sleeve = CGFloat(perSide) * pitch + 2
        width = 2 * sleeve + 8 + 6
    }

    var leftCollar: CGFloat { 3 + sleeve }
    var rightCollar: CGFloat { width - 3 - sleeve }

    /// Plate i's left edge: even plates go left, odd right, from the collars out.
    func plateX(_ i: Int) -> CGFloat {
        let j = CGFloat(i / 2)
        return i % 2 == 1 ? rightCollar + 1 + j * pitch : leftCollar - 1.5 - plateWidth - j * pitch
    }
}

nonisolated struct LgrBarRods: Shape {
    let geometry: LgrBarGeometry
    func path(in rect: CGRect) -> Path {
        Path(roundedRect: CGRect(x: 0, y: LgrBarGeometry.height / 2 - 1, width: geometry.width, height: 2), cornerRadius: 1)
    }
}

nonisolated struct LgrBarCollars: Shape {
    let geometry: LgrBarGeometry
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let y = LgrBarGeometry.height / 2 - 5
        p.addRoundedRect(in: CGRect(x: geometry.leftCollar - 0.5, y: y, width: 2, height: 10), cornerSize: CGSize(width: 1, height: 1))
        p.addRoundedRect(in: CGRect(x: geometry.rightCollar - 1.5, y: y, width: 2, height: 10), cornerSize: CGSize(width: 1, height: 1))
        return p
    }
}

/// The plates, `filled` of them; a fractional last plate is the newest one
/// still sliding in from the outside.
nonisolated struct LgrBarPlates: Shape {
    let geometry: LgrBarGeometry
    var filled: Double

    var animatableData: Double {
        get { filled }
        set { filled = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let count = Int(filled.rounded(.up))
        guard count > 0 else { return p }
        let y = LgrBarGeometry.height / 2 - 9
        for i in 0..<min(count, geometry.slots) {
            let part = min(1, max(0, filled - Double(i)))
            let away = CGFloat(1 - part) * 8
            let x = geometry.plateX(i) + (i % 2 == 1 ? away : -away)
            p.addRoundedRect(in: CGRect(x: x, y: y, width: geometry.plateWidth, height: 18),
                             cornerSize: CGSize(width: 0.8, height: 0.8))
        }
        return p
    }
}

// MARK: - The number pad

/// The logger's number pad (lg-view.js PAD): four columns of pills, the
/// digits on the key grey in Unbounded, the function keys on the raised
/// grey, the go key white. The keys keep the shared pad's names (`key-8`).
struct LgrPad: View {
    let keys: [NumberPad.Key]
    var height: CGFloat = 48
    let tap: (String) -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            ForEach(keys) { key in
                Button { tap(key.id) } label: {
                    face(key)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(key.role == .go ? BruutColor.ink : BruutColor.text)
                        .frame(maxWidth: .infinity, minHeight: height)
                        .background(Capsule().fill(fill(key)))
                        .contentShape(.capsule)
                }
                .buttonStyle(LgrPress())
                .accessibilityLabel(spoken(key))
                .accessibilityIdentifier("key-\(key.id)")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    @ViewBuilder
    private func face(_ key: NumberPad.Key) -> some View {
        if key.id == "⌫" {
            Image(systemName: "delete.left").font(BruutFont.text(17, .semibold, type))
        } else if let symbol = key.symbol, key.label == nil {
            Image(systemName: symbol).font(BruutFont.text(17, .semibold, type))
        } else {
            let text = key.label ?? key.id
            switch key.role {
            case .digit: Text(text).font(BruutFont.wide(20, type)).monospacedDigit()
            case .fn: Text(text).font(BruutFont.text(text.count > 3 ? 15 : 17, .semibold, type)).monospacedDigit()
            case .go: Text(text).font(BruutFont.text(17, .bold, type))
            }
        }
    }

    private func fill(_ key: NumberPad.Key) -> Color {
        switch key.role {
        case .digit: BruutColor.key
        case .fn: BruutColor.raised
        case .go: BruutColor.text
        }
    }

    private func spoken(_ key: NumberPad.Key) -> String {
        if let s = key.spoken { return s }
        switch key.id {
        case "⌫": return "Delete"
        case "last": return "Copy previous"
        default: return key.label ?? key.id
        }
    }
}

/// A key press: in a little and back on the press spring.
struct LgrPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        LgrPressFace(label: configuration.label, pressed: configuration.isPressed)
    }
}

private struct LgrPressFace<Label: View>: View {
    let label: Label
    let pressed: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        label
            .scaleEffect(pressed && !reduceMotion ? 0.95 : 1)
            .brightness(pressed ? 0.06 : 0)
            .animation(BruutSpring.pick(BruutSpring.press, reduceMotion: reduceMotion), value: pressed)
    }
}

// MARK: - The dock

extension View {
    /// The docked panel: the raised grey, 22 pt corners and a dark drop
    /// shadow to lift it off the list (no glow, no outline light).
    func lgrDock(radius: CGFloat = 22) -> some View {
        background {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(BruutColor.raised)
                .shadow(color: Color.black.opacity(0.6), radius: 16, y: 12)
        }
    }
}

/// The dock's one line (lg-view.js NEXTLINE): a caps label (FIRST UP, NEXT,
/// UP NOW in emerald once a rest has run out, ALL IN) and the set, 44 tall.
struct LgrNextLine: View {
    enum Kind: Equatable {
        case first, next, upNow, allIn

        var word: String {
            switch self {
            case .first: "First up"
            case .next: "Next"
            case .upNow: "Up now"
            case .allIn: "All in"
            }
        }

        var green: Bool { self == .upNow || self == .allIn }
    }

    let label: Kind
    let text: String
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: 8) {
            BruutEyebrow(text: label.word, color: label.green ? BruutColor.green : BruutColor.grey2)
                .fixedSize()
            Text(text)
                .font(BruutFont.text(14, .semibold, type))
                .monospacedDigit()
                .foregroundStyle(BruutColor.text)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 44)
        .contentTransition(.opacity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("loggerNextLine")
    }

    /// What the line says, from the session (pure so it can be tested).
    static func kind(setsDone: Int, warmupsDone: Bool, upNow: Bool, hasNext: Bool) -> Kind {
        guard hasNext else { return .allIn }
        if upNow { return .upNow }
        return setsDone == 0 && !warmupsDone ? .first : .next
    }
}

/// The dock's undo: an arrow, 44 square, dimmed when there's nothing to take back.
struct LgrUndoKey: View {
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            BruutGlyphView(glyph: .back, size: 20, color: BruutColor.text)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.28)
        .disabled(!enabled)
        .accessibilityLabel("Undo last set")
        .accessibilityIdentifier("undoSet")
    }
}

/// The header's solid dumbbell beside the workout's name (lg-view.js DUMB),
/// on a 27 × 24 grid.
nonisolated struct LgrDumbbell: Shape {
    func path(in rect: CGRect) -> Path {
        let k = min(rect.width / 27, rect.height / 24)
        let ox = rect.midX - 13.5 * k, oy = rect.midY - 12 * k
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGRect {
            CGRect(x: ox + x * k, y: oy + y * k, width: w * k, height: h * k)
        }
        var p = Path()
        p.addRoundedRect(in: box(1, 7, 4.6, 10, 0), cornerSize: CGSize(width: 1.8 * k, height: 1.8 * k))
        p.addRoundedRect(in: box(21.4, 7, 4.6, 10, 0), cornerSize: CGSize(width: 1.8 * k, height: 1.8 * k))
        p.addRoundedRect(in: box(5.2, 5, 3.6, 14, 0), cornerSize: CGSize(width: 1.6 * k, height: 1.6 * k))
        p.addRoundedRect(in: box(18.2, 5, 3.6, 14, 0), cornerSize: CGSize(width: 1.6 * k, height: 1.6 * k))
        p.addRect(box(8.4, 10.4, 10.2, 3.2, 0))
        return p
    }
}

/// Gives a combined element its own words when it has them.
struct LgrSpoken: ViewModifier {
    let text: String?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let text { content.accessibilityLabel(text) } else { content }
    }
}

extension EnvironmentValues {
    /// Bumped when the next set's tick should breathe once: its rest ran
    /// out (S2), or the logger opened with nothing logged (S3). `@Entry`,
    /// as Board.swift and Shell.swift already use on this toolchain.
    @Entry var lgrBreathe: Int = 0
}

// MARK: - Weight up (S6) and the coach's pen (S9)

/// The weight-up roll (motion spec S6) plays once per workout, for up to
/// three lifts, 140 ms apart. Keeps which lifts have had it.
enum LgrWeightUp {
    private static var claimed: [String: [String]] = [:]

    /// The lift's place in the roll for this workout, or nil when it has
    /// had it already or three have gone.
    static func claim(_ liftID: String, workout: Date?) -> Int? {
        let key = workout.map { String($0.timeIntervalSince1970) } ?? "none"
        var list = claimed[key] ?? []
        guard !list.contains(liftID), list.count < 3 else { return nil }
        list.append(liftID)
        claimed[key] = list
        return list.count - 1
    }
}

/// A chip or line that slides in from 10 pt on the right (settle), after
/// `delay` seconds; still in UI tests, a fade under Reduce Motion.
struct LgrSlideIn: ViewModifier {
    var delay: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = Motion.uiTesting

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(x: shown || reduceMotion ? 0 : 10)
            .onAppear {
                guard !shown else { return }
                withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)?.delay(delay)) { shown = true }
            }
    }
}

/// The coach's pen (motion spec S9): a line strikes the old number
/// (140 ms), then the old number goes up and out while the new one comes up
/// (settle); Raise at +410 for the first one. Once per launch for each `id`.
/// The real number is in place for VoiceOver throughout.
struct LgrPenNumber: View {
    let id: String
    let old: String?
    let new: String
    var font: Font
    var color: Color = BruutColor.text
    var delay: Double = 0
    var haptic = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 0 the old number, 1 struck, 2 the new one coming up, 3 done.
    @State private var phase = 0
    /// This view is the one writing it (the pen plays once per id).
    @State private var mine = false
    private static var played: Set<String> = []

    var body: some View {
        ZStack(alignment: .leading) {
            Text(new)
                .font(font)
                .foregroundStyle(color)
                .monospacedDigit()
                .opacity(showsNew ? 1 : 0)
                .offset(y: showsNew || reduceMotion ? 0 : 7)
            if let old, showsOld {
                Text(old)
                    .font(font)
                    .foregroundStyle(color)
                    .monospacedDigit()
                    .overlay {
                        Capsule().fill(BruutColor.grey1)
                            .frame(height: 2)
                            .padding(.horizontal, -2)
                            .scaleEffect(x: phase >= 1 ? 1 : 0, anchor: .leading)
                    }
                    .opacity(phase >= 2 ? 0 : 1)
                    .offset(y: phase >= 2 && !reduceMotion ? -7 : 0)
                    .accessibilityHidden(true)
            }
        }
        .fixedSize()
        .task { await write() }
    }

    /// The old number is drawn only while this view writes it, or before
    /// the first write; never in UI tests or once it has played.
    private var showsOld: Bool {
        guard old != nil, !Motion.uiTesting, phase < 3 else { return false }
        return mine || !Self.played.contains(id)
    }

    private var showsNew: Bool { !showsOld || phase >= 2 }

    private func write() async {
        guard old != nil, !Motion.uiTesting, !Self.played.contains(id) else {
            if mine { phase = 3 }
            return
        }
        mine = true
        Self.played.insert(id)
        try? await Task.sleep(for: .milliseconds(Int(delay * 1000)))
        if reduceMotion {
            withAnimation(BruutSpring.fade) { phase = 2 }
        } else {
            withAnimation(.timingCurve(0.3, 0, 0.3, 1, duration: 0.14)) { phase = 1 }
            try? await Task.sleep(for: .milliseconds(260))
            withAnimation(BruutSpring.settle) { phase = 2 }
        }
        try? await Task.sleep(for: .milliseconds(150))
        if haptic { Feel.play(.raise, ownTap: false) }
        try? await Task.sleep(for: .milliseconds(300))
        phase = 3
    }
}

// MARK: - Keys and words for the logger's other pages

/// The logger's keys. Build 29 leaves the logger's own look for its
/// redesign (mockups/logger-b29): the main action keeps its white key
/// until then; the neutral key is the secondary.
enum LgrKey {
    /// The page's main action: white, dark words (the logger only).
    static func primary(_ height: CGFloat = 56) -> LgrWhiteKeyStyle {
        LgrWhiteKeyStyle(height: height)
    }

    /// A neutral key: the secondary.
    static func plain(_ height: CGFloat = 48) -> BruutKeyStyle {
        BruutKeyStyle(height: height)
    }
}

/// The logger's white key, kept as it was until the logger's redesign.
struct LgrWhiteKeyStyle: ButtonStyle {
    var height: CGFloat = 56

    func makeBody(configuration: Configuration) -> some View {
        LgrWhiteKeyFace(label: configuration.label, pressed: configuration.isPressed, height: height)
    }
}

private struct LgrWhiteKeyFace<Label: View>: View {
    let label: Label
    let pressed: Bool
    let height: CGFloat
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        label
            .font(BruutFont.text(15, .semibold, type))
            .foregroundStyle(BruutColor.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Capsule().fill(BruutColor.text))
            .contentShape(.capsule)
            .scaleEffect(pressed && !reduceMotion ? 0.97 : 1)
            .animation(BruutSpring.pick(BruutSpring.press, reduceMotion: reduceMotion), value: pressed)
    }
}

/// The logger pages' words: a row title, a grey line, a caps label.
struct LgrWords: ViewModifier {
    enum Role { case title, sub, caption }
    let role: Role
    @Environment(\.dynamicTypeSize) private var type

    @ViewBuilder
    func body(content: Content) -> some View {
        switch role {
        case .title:
            content.font(BruutFont.text(15, .semibold, type)).foregroundStyle(BruutColor.text)
        case .sub:
            content.font(BruutFont.text(13, .medium, type)).foregroundStyle(BruutColor.grey2)
        case .caption:
            content.font(BruutFont.text(11, .bold, type)).tracking(BruutFont.capsTracking).foregroundStyle(BruutColor.grey2)
        }
    }
}

extension View {
    func lgrTitle() -> some View { modifier(LgrWords(role: .title)) }
    func lgrSub() -> some View { modifier(LgrWords(role: .sub)) }
    func lgrCaption() -> some View { modifier(LgrWords(role: .caption)) }
}
