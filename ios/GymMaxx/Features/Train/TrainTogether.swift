import SwiftUI

/// Someone you lift with. Sample people until friends are real, so Train
/// Together is reachable only in the screenshot walk (-uiTesting): the
/// workout preview hides its entry in real builds.
struct GymFriend: Identifiable, Hashable {
    let name: String
    let handle: String
    let tone: Color
    var joined: Bool
    var id: String { handle }
    var initial: String { String(name.prefix(1)) }

    static let sample: [GymFriend] = [
        .init(name: "Jordan", handle: "@jordanlifts", tone: Color(white: 0.56), joined: true),
        .init(name: "Maya", handle: "@mayab", tone: Color(white: 0.43), joined: true),
        .init(name: "Theo", handle: "@theo.r", tone: Color(white: 0.66), joined: false),
        .init(name: "Sam", handle: "@samk", tone: Color(white: 0.34), joined: false),
    ]
}

/// Pick who you're lifting with tonight. Everyone gets the same lifts,
/// each filled in with their own numbers. A page in Train's kit.
struct TrainTogetherView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type
    @State private var adding = true
    @State private var query = ""

    private var found: [GymFriend] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return GymFriend.sample.filter { q.isEmpty || $0.name.lowercased().contains(q) || $0.handle.contains(q) }
    }

    private func isIn(_ f: GymFriend) -> Bool { session.crew.contains { $0.id == f.id } }

    var body: some View {
        TrnPage(title: "Train together") {
            TrnTitle(label: session.crew.isEmpty ? "Solo" : "\(session.crew.count + 1) in",
                     title: session.crew.isEmpty ? "Just you" : "\(session.crew.count + 1) lifting")
            TrnNote(text: "Same lifts, each with your own weights.")
                .padding(.top, 6)
            avatarRow
                .padding(.horizontal, TrnMetrics(m: .phone).gutter)
                .padding(.top, 14)
            if adding {
                panel
                    .transition(.opacity)
            }
            if !session.crew.isEmpty {
                TrnSection(title: "Tonight", note: "\(min(3, session.lifts.count))", bottom: 10)
                VStack(spacing: 0) {
                    ForEach(Array(session.lifts.prefix(3).enumerated()), id: \.element.id) { i, lift in
                        TrnLiftRow(lift: lift, last: i == min(3, session.lifts.count) - 1)
                    }
                }
                .trnCard(top: 2, bottom: 2)
                .transition(.opacity)
                TrnNote(text: "Each person's weights come from their own history.")
                    .padding(.top, 8)
            }
        }
        .animation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion), value: session.crew)
        .animation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion), value: adding)
    }

    private var avatarRow: some View {
        HStack(spacing: 0) {
            HStack(spacing: -10) {
                face("S", BruutColor.text).zIndex(10)
                ForEach(Array(session.crew.enumerated()), id: \.element.id) { i, f in
                    face(f.initial, f.tone)
                        .zIndex(Double(9 - i))
                        .transition(.opacity)
                }
            }
            Button {
                Feel.play(.tick)
                adding.toggle()
            } label: {
                TrnGlyph(kind: .plus, size: 18, color: BruutColor.ink)
                    .rotationEffect(.degrees(adding ? 45 : 0))
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(BruutColor.text))
            }
            .buttonStyle(BruutPressStyle())
            .padding(.leading, 14)
            .accessibilityLabel(adding ? "Close" : "Add people")
            .accessibilityIdentifier("togetherAdd")
        }
        .accessibilityElement(children: .contain)
    }

    private func face(_ letter: String, _ tone: Color) -> some View {
        Text(letter)
            .font(BruutFont.text(16, .bold, type))
            .foregroundStyle(BruutColor.ink)
            .frame(width: 48, height: 48)
            .background(Circle().fill(tone))
            .overlay(Circle().stroke(BruutColor.page, lineWidth: 3))
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var panel: some View {
        TrnSection(title: "Add people")
        HStack(spacing: 8) {
            TextField("Search gym friends", text: $query)
                .font(BruutFont.text(15, .medium, type))
                .foregroundStyle(BruutColor.text)
                .tint(BruutColor.red)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(BruutColor.raised))
        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(BruutColor.rim, lineWidth: 1) }
        .padding(.horizontal, TrnMetrics(m: .phone).gutter)
        VStack(spacing: 0) {
            ForEach(Array(found.enumerated()), id: \.element.id) { i, f in
                HStack(spacing: 12) {
                    Text(f.initial)
                        .font(BruutFont.text(13, .bold, type))
                        .foregroundStyle(BruutColor.ink)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(f.tone))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(f.name)
                            .font(BruutFont.text(15, .semibold, type))
                            .foregroundStyle(BruutColor.text)
                        Text(f.handle)
                            .font(BruutFont.text(13, .medium, type))
                            .foregroundStyle(BruutColor.grey2)
                    }
                    Spacer(minLength: 0)
                    // In is a green word, never a green fill.
                    TrnChip(text: isIn(f) ? "Remove" : "Add", on: false, id: "together-\(f.name)") { toggle(f) }
                }
                .frame(minHeight: 52)
                .overlay(alignment: .bottom) {
                    if i < found.count - 1 { Rectangle().fill(BruutColor.hair).frame(height: 1).padding(.leading, 44) }
                }
            }
            if found.isEmpty {
                Text("No one by that name yet.")
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey2)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
        }
        .trnCard(top: 2, bottom: 2)
        .padding(.top, 8)
    }

    private func toggle(_ f: GymFriend) {
        Feel.selection()
        if isIn(f) {
            session.crew.removeAll { $0.id == f.id }
        } else {
            var joined = f
            joined.joined = true
            session.crew.append(joined)
        }
    }
}
