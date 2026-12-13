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
/// each filled in with their own numbers.
struct TrainTogetherView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var adding = true
    @State private var query = ""

    private var found: [GymFriend] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return GymFriend.sample.filter { q.isEmpty || $0.name.lowercased().contains(q) || $0.handle.contains(q) }
    }

    private func isIn(_ f: GymFriend) -> Bool { session.crew.contains { $0.id == f.id } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                VStack(alignment: .leading, spacing: 0) {
                    BoardHeader {
                        Text("Train together").boardTag().accessibilityAddTraits(.isHeader)
                    } trailing: {
                        Text(session.crew.isEmpty ? "Solo" : "\(session.crew.count + 1) in")
                            .boardTag(14).foregroundStyle(Sprint.muted)
                    }
                    VStack(alignment: .leading, spacing: Space.g4) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(session.crew.isEmpty ? "Just you" : "\(session.crew.count + 1) lifting")
                                .font(.displayHero).textCase(.uppercase)
                                .contentTransition(.numericText())
                            Text("Same lifts, each with your own weights.").tSub()
                        }
                        avatarRow
                    }
                    .padding(14)
                }
                .boardCard()

                if adding {
                    panel
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.85, anchor: .topLeading).combined(with: .opacity))
                }

                if !session.crew.isEmpty {
                    VStack(alignment: .leading, spacing: Space.g2) {
                        Board("Tonight") {
                            Text("\(min(3, session.lifts.count))").boardTag(14).foregroundStyle(Sprint.muted)
                        } content: {
                            VStack(spacing: 0) {
                                ForEach(Array(session.lifts.prefix(3).enumerated()), id: \.element.id) { i, lift in
                                    tonightRow(lift, divider: i < min(3, session.lifts.count) - 1)
                                }
                            }
                        }
                        Text("Each person's weights come from their own history.").tSub().padding(.top, Space.g1)
                    }
                    .transition(.opacity)
                }
            }
            .sprintScreen()
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .animation(Motion.settle, value: session.crew)
        .animation(Motion.settle, value: adding)
    }

    /// One of tonight's lifts on the board: the tile, the name and target,
    /// and your weight.
    private func tonightRow(_ lift: Lift, divider: Bool) -> some View {
        HStack(spacing: Space.g3) {
            LiftThumb(name: lift.name, glyph: lift.glyph, size: 34)
            TitleSub(title: lift.name, sub: lift.target)
            Spacer(minLength: Space.g2)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(Units.number(lift.today)).font(.numeralRow)
                UnitText(Units.current.symbol)
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 56)
        .overlay(alignment: .bottom) {
            if divider { BoardRule().padding(.leading, 14) }
        }
        .accessibilityElement(children: .combine)
    }

    private var avatarRow: some View {
        HStack(spacing: 0) {
            HStack(spacing: -10) {
                face("S", .white).zIndex(10)
                ForEach(Array(session.crew.enumerated()), id: \.element.id) { i, f in
                    face(f.initial, f.tone)
                        .zIndex(Double(9 - i))
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                }
            }
            Button {
                adding.toggle()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.black)
                    .rotationEffect(.degrees(adding ? 45 : 0))
                    .frame(width: 44, height: 44)
                    .background(Color.white, in: .circle)
            }
            .buttonStyle(.plain)
            .padding(.leading, 14)
            .accessibilityLabel(adding ? "Close" : "Add people")
            .accessibilityIdentifier("togetherAdd")
        }
        .accessibilityElement(children: .contain)
    }

    private func face(_ letter: String, _ tone: Color) -> some View {
        Text(letter)
            .font(.callout.weight(.bold))
            .foregroundStyle(.black)
            .frame(width: 48, height: 48)
            .background(tone, in: .circle)
            .overlay(Circle().stroke(BoardPalette.surface, lineWidth: 3))
            .accessibilityHidden(true)
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            Text("Add people").tTitle()
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted)
                TextField("Search gym friends", text: $query)
                    .font(.footnote.weight(.medium))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            .padding(.horizontal, Space.g3)
            .frame(height: 44)
            .background(Sprint.s2, in: .rect(cornerRadius: Radius.control, style: .continuous))
            ForEach(found) { f in
                HStack(spacing: 10) {
                    Text(f.initial).font(.footnote.weight(.bold)).foregroundStyle(.black)
                        .frame(width: 36, height: 36).background(f.tone, in: .circle)
                    TitleSub(title: f.name, sub: f.handle)
                    Spacer(minLength: 0)
                    Button(isIn(f) ? "Remove" : "Add") { toggle(f) }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isIn(f) ? Sprint.done : .white)
                        .frame(minWidth: 72, minHeight: 32)
                        // In is a green word, never a green fill.
                        .background(Color.white.opacity(0.1), in: .capsule)
                        .frame(minHeight: 44)
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("together-\(f.name)")
                }
                .frame(minHeight: 44)
            }
            if found.isEmpty {
                Text("No one by that name yet.").tSub().padding(.vertical, Space.g2)
            }
        }
        .padding(14)
        .boardCard()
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
