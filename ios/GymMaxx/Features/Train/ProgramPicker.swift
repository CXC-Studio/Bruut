import SwiftUI

/// A training program you can switch to.
struct Program: Identifiable, Hashable {
    let words: [String]
    let days: Int
    let weeks: Int
    let minutes: Int
    let tags: [String]
    /// Monday to Sunday: a letter for each training day, "-" for rest.
    let week: String

    var id: String { name }
    var name: String { words.joined(separator: " ") }
    var detail: String { "\(days) days · \(weeks) weeks · \(minutes) min" }
    var short: String { words.map { String($0.first ?? " ") }.joined() }

    static let all: [Program] = [
        .init(words: ["Upper", "Lower"], days: 4, weeks: 10, minutes: 60, tags: ["Strength", "Beginner"], week: "UL-UL--"),
        .init(words: ["Full", "Body"], days: 3, weeks: 8, minutes: 50, tags: ["Busy weeks", "Beginner"], week: "F-F-F--"),
        .init(words: ["Push", "Pull", "Legs"], days: 6, weeks: 8, minutes: 65, tags: ["Muscle", "Intermediate"], week: "PPLPPL-"),
        .init(words: ["5/3/1"], days: 4, weeks: 12, minutes: 55, tags: ["Strength", "Advanced"], week: "S-B-DO-"),
        .init(words: ["Glute", "Focus"], days: 4, weeks: 8, minutes: 55, tags: ["Lower body", "All levels"], week: "G-U-G-U"),
    ]
}

/// Pick a program. The name fills the screen in huge type with the later
/// words in outline behind it; tiles at the bottom flip between programs.
struct ProgramPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("program") private var current = "Push Pull Legs"
    @State private var index = 2

    private var program: Program { Program.all[index] }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            HStack {
                Text("Pick a program").tCap()
                Spacer()
                Text("\(Text(String(format: "%02d", index + 1)).foregroundStyle(.white)) / \(String(format: "%02d", Program.all.count))")
                    .font(.display(20, .heavy)).monospacedDigit()
                    .foregroundStyle(Sprint.muted)
                    .contentTransition(.numericText(value: Double(index)))
                    .accessibilityLabel("Program \(index + 1) of \(Program.all.count)")
            }

            VStack(alignment: .leading, spacing: Space.g4) {
                title
                    .frame(maxWidth: .infinity, minHeight: 196, alignment: .topLeading)
                VStack(alignment: .leading, spacing: Space.g2) {
                    Text(program.detail).tTitle()
                    HStack(spacing: 6) {
                        ForEach(program.tags, id: \.self) { t in
                            Text(t).font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
                                .padding(.horizontal, Space.g3).frame(height: 32)
                                .background(Sprint.s2, in: .capsule)
                        }
                    }
                }
                weekRow
            }
            .id(program.id)
            .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))

            Spacer(minLength: 0)

            HStack(spacing: 6) {
                ForEach(Array(Program.all.enumerated()), id: \.element.id) { i, p in
                    Button { withAnimation(Motion.brisk) { index = i } } label: {
                        Text(p.short)
                            .font(.display(18, .heavy))
                            .foregroundStyle(i == index ? Color.white : Sprint.muted)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(Sprint.s1, in: .rect(cornerRadius: 12, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(Sprint.coral, lineWidth: i == index ? 2 : 0)
                            }
                            .offset(y: i == index ? -3 : 0)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(p.name)
                    .accessibilityAddTraits(i == index ? .isSelected : [])
                    .accessibilityIdentifier("program-\(i)")
                }
            }

            Button(program.name == current ? "You're on this program" : "Start this program") {
                current = program.name
                dismiss()
            }
            .buttonStyle(.sprint(program.name == current ? .secondary : .primary))
            .disabled(program.name == current)
            .padding(.bottom, Space.g2)
            .accessibilityIdentifier("startProgram")
        }
        .sprintScreen()
        .background(Sprint.bg)
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: index)
        .gesture(
            DragGesture(minimumDistance: 30).onEnded { g in
                guard abs(g.translation.width) > abs(g.translation.height) else { return }
                withAnimation(Motion.brisk) {
                    index = max(0, min(Program.all.count - 1, index + (g.translation.width < 0 ? 1 : -1)))
                }
            }
        )
        .onAppear { index = Program.all.firstIndex { $0.name == current } ?? 2 }
    }

    /// First word solid, the rest in outline. Outline type lives only here.
    private var title: some View {
        VStack(alignment: .leading, spacing: -10) {
            ForEach(Array(program.words.enumerated()), id: \.offset) { i, w in
                OutlineWord(text: w, outline: i > 0, strength: i == 1 ? 0.55 : 0.28)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(program.name)
        .accessibilityAddTraits(.isHeader)
    }

    private var weekRow: some View {
        HStack(spacing: 5) {
            ForEach(Array(zip(["M", "T", "W", "T", "F", "S", "S"], program.week).enumerated()), id: \.offset) { _, pair in
                let on = pair.1 != "-"
                VStack(spacing: 5) {
                    Text(on ? String(pair.1) : "")
                        .font(.display(17, .heavy))
                        .foregroundStyle(on ? Sprint.coralInk : .clear)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(on ? Sprint.coral : .clear, in: .rect(cornerRadius: 9, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Sprint.line, lineWidth: on ? 0 : 1)
                        }
                    Text(pair.0).font(.caption2.weight(.semibold)).foregroundStyle(Sprint.faint)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Trains \(program.days) days a week")
    }
}

/// A word in the giant condensed face, solid or drawn as an outline.
private struct OutlineWord: View {
    let text: String
    let outline: Bool
    let strength: Double

    var body: some View {
        let word = Text(text.uppercased()).font(.display(82))
        if outline {
            // Outline: the word drawn eight times a hair off centre, then
            // filled with the background colour so only the edge shows.
            ZStack {
                ZStack {
                    ForEach(0..<8, id: \.self) { k in
                        let a = Double(k) * .pi / 4
                        word.foregroundStyle(.white).offset(x: cos(a) * 1.5, y: sin(a) * 1.5)
                    }
                }
                .compositingGroup()
                .opacity(strength)
                word.foregroundStyle(Sprint.bg)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
        } else {
            word.foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.5)
        }
    }
}
