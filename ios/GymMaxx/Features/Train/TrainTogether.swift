import SwiftUI

/// Someone you lift with. Sample people until friends are real.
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
                VStack(alignment: .leading, spacing: Space.g4) {
                    VStack(alignment: .leading, spacing: 2) {
                        Caps(text: "Train together", color: Sprint.coral)
                        Text(session.crew.isEmpty ? "Just you" : "\(session.crew.count + 1) lifting")
                            .font(.display(44, .heavy)).textCase(.uppercase)
                            .contentTransition(.numericText())
                        Text("Same lifts, each with your own weights.").tSub()
                    }
                    avatarRow
                }
                .padding(Space.g4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background { HeroBackground(glow: Sprint.coral, ghost: .barbell) }
                .clipShape(.rect(cornerRadius: 24, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 1) }

                if adding {
                    panel
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.85, anchor: .topLeading).combined(with: .opacity))
                }

                if !session.crew.isEmpty {
                    VStack(alignment: .leading, spacing: Space.g2) {
                        Caps(text: "Tonight")
                        ListCard {
                            ForEach(Array(session.lifts.prefix(3).enumerated()), id: \.element.id) { i, lift in
                                Row(divider: i < min(3, session.lifts.count) - 1) {
                                    HStack(spacing: Space.g3) {
                                        LiftThumb(name: lift.name, glyph: lift.glyph, size: 40)
                                        TitleSub(title: lift.name, sub: lift.target)
                                    }
                                } trailing: {
                                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                                        Text("\(lift.today)").font(.display(20, .heavy)).monospacedDigit()
                                        UnitText("lb")
                                    }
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
        .animation(Motion.brisk, value: session.crew)
        .animation(Motion.brisk, value: adding)
        .sensoryFeedback(.selection, trigger: session.crew.count)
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
            .overlay(Circle().stroke(Sprint.s1, lineWidth: 3))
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
                        .foregroundStyle(isIn(f) ? Sprint.coral : .white)
                        .frame(minWidth: 72, minHeight: 32)
                        .background(isIn(f) ? Sprint.coralSoft : Color.white.opacity(0.1), in: .capsule)
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("together-\(f.name)")
                }
                .frame(minHeight: 44)
            }
            if found.isEmpty {
                Text("No one by that name yet.").tSub().padding(.vertical, Space.g2)
            }
        }
        .padding(Space.g4)
        .background(Sprint.s1, in: .rect(cornerRadius: Radius.panel, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: Radius.panel, style: .continuous).strokeBorder(Color.white.opacity(0.05), lineWidth: 1) }
    }

    private func toggle(_ f: GymFriend) {
        if isIn(f) {
            session.crew.removeAll { $0.id == f.id }
        } else {
            var joined = f
            joined.joined = true
            session.crew.append(joined)
        }
    }
}
