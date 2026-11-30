import SwiftUI

/// Segmented, glowing ring. Each segment's length is its weight in the score;
/// how much of it is lit is that component's value.
struct ScoreRing: View {
    let components: [ScoreComponent]
    let score: Int
    var lineWidth: CGFloat = 16

    @State private var reveal: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Arc: Identifiable {
        let id: String
        let start: CGFloat
        let end: CGFloat
        let fill: CGFloat
        let color: Color
    }

    private var arcs: [Arc] {
        let gap: CGFloat = 0.045
        let totalWeight = CGFloat(components.map(\.weight).reduce(0, +))
        let usable = 1 - gap * CGFloat(components.count)
        var cursor = gap / 2
        return components.map { component in
            let span = usable * CGFloat(component.weight) / totalWeight
            defer { cursor += span + gap }
            return Arc(
                id: component.id,
                start: cursor,
                end: cursor + span,
                fill: CGFloat(component.value) / 100,
                color: component.accent.color
            )
        }
    }

    var body: some View {
        ZStack {
            ForEach(arcs) { arc in
                Circle()
                    .trim(from: arc.start, to: arc.end)
                    .stroke(arc.color.opacity(0.14), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                Circle()
                    .trim(from: arc.start, to: arc.start + (arc.end - arc.start) * arc.fill * reveal)
                    .stroke(arc.color.gradient, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .shadow(color: arc.color.opacity(0.55), radius: 10)
            }
        }
        .rotationEffect(.degrees(-90))
        .padding(lineWidth / 2)
        .overlay {
            VStack(spacing: 2) {
                Text(Int(Double(score) * reveal), format: .number)
                    .font(.metric(68))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(score) * reveal))
                Text("Daily Score")
                    .eyebrowStyle()
            }
        }
        .onAppear {
            if reduceMotion {
                reveal = 1
            } else {
                withAnimation(Motion.reveal.delay(0.15)) { reveal = 1 }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Daily score \(score) out of 100")
    }
}

#Preview {
    ScoreRing(components: Mock.scoreBreakdown, score: Mock.score)
        .frame(width: 240, height: 240)
        .padding()
        .background(AmbientBackground())
}
