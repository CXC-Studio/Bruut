import SwiftUI

/// First run only. The wordmark rises, then three short pages read like a
/// story: each word lights up in turn over a glow that rises from the
/// bottom. Skip is always there. With Reduce Motion, each sentence shows
/// whole and the glow holds still.
struct OnboardingView: View {
    let done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var intro = !Motion.uiTesting
    @State private var markShown = Motion.uiTesting
    @State private var page = 0
    @State private var lit = 0
    @State private var breathe = false

    struct Word { var text: String; var icon: String? = nil }

    private let pages: [[Word]] = [
        [.init(text: "Bruut"), .init(text: "reads"), .init(text: "your"), .init(text: "sleep", icon: "moon.fill"), .init(text: "and"),
         .init(text: "heart", icon: "heart.fill"), .init(text: "then"), .init(text: "picks"), .init(text: "today's"), .init(text: "weight.", icon: "dumbbell.fill")],
        [.init(text: "You"), .init(text: "lift."), .init(text: "It"), .init(text: "counts"), .init(text: "every"), .init(text: "set,"),
         .init(text: "every"), .init(text: "plate,"), .init(text: "every"), .init(text: "record.", icon: "trophy.fill")],
        [.init(text: "Short"), .init(text: "on"), .init(text: "sleep?"), .init(text: "It"), .init(text: "eases"), .init(text: "off."),
         .init(text: "Fresh?"), .init(text: "It"), .init(text: "pushes"), .init(text: "harder.")],
    ]

    private var words: [Word] { pages[page] }
    private var last: Bool { page == pages.count - 1 }

    var body: some View {
        ZStack {
            Color.clear.bruutBackground().ignoresSafeArea()
            glow
            if intro {
                wordmark.transition(.opacity)
            } else {
                story.transition(.opacity)
            }
        }
        .task { await playIntro() }
        .task(id: page) { await light() }
        .sensoryFeedback(.selection, trigger: page)
    }

    // MARK: Intro

    private var wordmark: some View {
        HStack(spacing: 0) {
            ForEach(Array("BRUUT".enumerated()), id: \.offset) { i, c in
                Text(String(c))
                    .font(.display(64))
                    .foregroundStyle(i == 2 || i == 3 ? Sprint.coral : Color.white)
                    .opacity(markShown ? 1 : 0)
                    .offset(y: markShown || reduceMotion ? 0 : 24)
                    .animation((reduceMotion ? Motion.fade : Motion.glide).delay(Double(i) * Motion.stagger), value: markShown)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Bruut")
    }

    private func playIntro() async {
        guard intro else { return }
        markShown = true
        try? await Task.sleep(for: .seconds(1.2))
        withAnimation(Motion.glide) { intro = false }
    }

    // MARK: Story

    private var story: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Space.g3) {
                HStack(spacing: 4) {
                    ForEach(0..<pages.count, id: \.self) { i in
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.22))
                                Capsule().fill(Color.white).frame(width: geo.size.width * progress(i))
                            }
                        }
                        .frame(height: 3)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("Page \(page + 1) of \(pages.count)")
                Button("Skip", action: done)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityIdentifier("skipOnboarding")
            }
            .padding(.top, Space.g2)

            sentence
                .padding(.top, Space.g8)

            Spacer(minLength: 0)

            Button {
                if last { done() } else { withAnimation(Motion.glide) { page += 1 } }
            } label: {
                Text(last ? "Continue" : "Next")
                    .font(.display(21, .heavy))
                    .textCase(.uppercase)
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Color.white, in: .rect(cornerRadius: Radius.control, style: .continuous))
                    .contentTransition(.opacity)
            }
            .buttonStyle(.plain)
            .padding(.bottom, Space.g4)
            .accessibilityIdentifier(last ? "getStarted" : "glowNext")
        }
        .padding(.horizontal, Space.g4)
    }

    /// One Text, so the words wrap like a sentence. Lit words turn white,
    /// with their icon in coral; the rest wait in a dim grey.
    private var sentence: some View {
        var out = Text("")
        for (i, w) in words.enumerated() {
            let on = i < lit
            var piece = Text(w.text.uppercased()).foregroundStyle(on ? Color.white : Color.white.opacity(0.16))
            if let icon = w.icon {
                piece = Text("\(Text(Image(systemName: icon)).foregroundStyle(on ? Sprint.coral : Color.white.opacity(0.16))) \(piece)")
            }
            out = Text("\(out)\(piece)\(i < words.count - 1 ? " " : "")")
        }
        return out
            .font(.display(40, .heavy))
            .lineSpacing(-2)
            .shadow(color: Sprint.coral.opacity(lit > 0 ? 0.35 : 0), radius: 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(words.map(\.text).joined(separator: " "))
            .accessibilityAddTraits(.isHeader)
    }

    private func progress(_ i: Int) -> CGFloat {
        if i < page { return 1 }
        if i > page { return 0 }
        return words.isEmpty ? 0 : CGFloat(lit) / CGFloat(words.count)
    }

    private func light() async {
        if Motion.uiTesting || reduceMotion { lit = words.count; return }
        lit = 0
        if intro { try? await Task.sleep(for: .seconds(1.4)) }
        for _ in words {
            try? await Task.sleep(for: .seconds(0.16))
            if Task.isCancelled { return }
            withAnimation(Motion.fade) { lit += 1 }
        }
    }

    // MARK: Glow

    private var glowColors: [Color] {
        switch page {
        case 1: [Color(red: 1, green: 0.79, blue: 0.30).opacity(0.6), Color(red: 1, green: 0.55, blue: 0.24).opacity(0.2), .clear]
        case 2: [Color(red: 1, green: 0.31, blue: 0.24).opacity(0.75), Color(red: 0.7, green: 0.16, blue: 0.12).opacity(0.25), .clear]
        default: [Sprint.coral.opacity(0.75), Sprint.coral.opacity(0.22), .clear]
        }
    }

    private var glow: some View {
        GeometryReader { geo in
            Ellipse()
                .fill(RadialGradient(colors: glowColors, center: .center, startRadius: 0, endRadius: geo.size.width * 0.9))
                .frame(width: geo.size.width * 1.8, height: geo.size.height * 0.75)
                .blur(radius: 10)
                .scaleEffect(breathe ? 1.05 : 0.9)
                .offset(y: breathe ? 0 : geo.size.height * 0.06)
                .opacity(intro ? 0 : (breathe ? 1 : 0.8))
                .position(x: geo.size.width / 2, y: geo.size.height * 1.02)
                .animation(Motion.animation(Motion.glide, reduceMotion: reduceMotion), value: page)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion, !Motion.uiTesting else { breathe = true; return }
            // The slow breathe is this screen's own loop, kept as it was;
            // it never runs under Reduce Motion.
            withAnimation(.easeInOut(duration: 4).repeatForever(autoreverses: true)) { breathe = true }
        }
    }
}
