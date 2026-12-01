import SwiftUI

/// A number whose digits roll like an odometer. Each digit is a 0 to 9
/// column that slides to its value, so only the digits that change move,
/// up when the number grows and down when it shrinks.
///
/// Every digit takes its size from a hidden copy of its own glyph and is
/// clipped only at the top and bottom. The condensed italic face leans past
/// its box, so clipping the sides would shave the slant and fixed widths
/// would let neighbours overlap. Both stay right at every Dynamic Type size
/// because the hidden glyph scales with the font.
///
/// Reduce Motion and UI tests show the value straight away.
struct RollNumber: View {
    let text: String
    var from: String?
    var delay: Duration = .zero
    var font: Font = .display(40, .heavy)
    var color: Color = .white
    var animation: Animation = .spring(duration: 0.55, bounce: 0.12)
    /// Played once when a roll-in lands.
    var tick: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: String?

    init(_ text: String, from: String? = nil, delay: Duration = .zero, font: Font = .display(40, .heavy),
         color: Color = .white, animation: Animation = .spring(duration: 0.55, bounce: 0.12), tick: (() -> Void)? = nil) {
        self.text = text
        self.from = from
        self.delay = delay
        self.font = font
        self.color = color
        self.animation = animation
        self.tick = tick
    }

    init(_ value: Int, from: Int? = nil, delay: Duration = .zero, font: Font = .display(40, .heavy),
         color: Color = .white, animation: Animation = .spring(duration: 0.55, bounce: 0.12), tick: (() -> Void)? = nil) {
        self.init(value.formatted(.number.grouping(.automatic)), from: from.map { $0.formatted(.number.grouping(.automatic)) },
                  delay: delay, font: font, color: color, animation: animation, tick: tick)
    }

    private var still: Bool { reduceMotion || Motion.uiTesting }

    var body: some View {
        let current = shown ?? text
        let chars = Array(current)
        let cells = chars.enumerated().map { RollCell(key: chars.count - $0.offset, char: $0.element) }
        HStack(spacing: 0) {
            ForEach(cells) { cell in
                if let d = cell.char.wholeNumberValue {
                    RollDigit(digit: d)
                } else {
                    Text(verbatim: String(cell.char))
                }
            }
        }
        .font(font.monospacedDigit())
        .foregroundStyle(color)
        .lineLimit(1)
        .fixedSize()
        .animation(still ? nil : animation, value: current)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .task {
            guard !still, let from, from != text else { return }
            shown = from
            try? await Task.sleep(for: delay + .milliseconds(60))
            shown = nil
            tick?()
        }
    }

    /// The same shape with every digit at zero, for a roll up from nothing:
    /// "13.9k" starts as "00.0k".
    static func zeroed(_ text: String) -> String {
        String(text.map { $0.isNumber ? "0" : $0 })
    }
}

private nonisolated struct RollCell: Identifiable {
    /// Counted from the right, so the ones digit keeps its column when the
    /// number gains or loses a digit on the left.
    let key: Int
    let char: Character
    var id: Int { key }
}

private struct RollDigit: View {
    let digit: Int

    var body: some View {
        Text(verbatim: "\(digit)")
            .hidden()
            .overlay(alignment: .top) {
                GeometryReader { g in
                    VStack(spacing: 0) {
                        ForEach(0..<10, id: \.self) { n in
                            Text(verbatim: "\(n)")
                                .fixedSize()
                                .frame(width: g.size.width, height: g.size.height)
                        }
                    }
                    .offset(y: -CGFloat(digit) * g.size.height)
                }
            }
            // Clip the top and bottom only: the slant may lean past the sides.
            .mask { Rectangle().padding(.horizontal, -32) }
    }
}

/// A stepped roll for the record moment: ticks through the numbers from
/// `start` to `end`, calling `passed` the instant it beats `best`. Returns
/// immediately under Reduce Motion or UI tests.
@MainActor
func rollSteps(from start: Int, to end: Int, best: Int, over duration: Duration,
               set: @escaping (Int) -> Void, passed: @escaping () -> Void) async {
    guard end > start else { set(end); passed(); return }
    let range = end - start
    let steps = min(range, 24)
    let each = duration / steps
    var fired = false
    for s in 1...steps {
        let v = start + Int((Double(range) * Double(s) / Double(steps)).rounded())
        set(v)
        if !fired, v > best { fired = true; passed() }
        try? await Task.sleep(for: each)
    }
    if !fired { passed() }
}
