import SwiftUI

/// First run only. The wordmark rises, then three short pages read like a
/// story: each word lights up in turn, white on black, no glow. Skip is
/// always there. The primary Next is the page's one action and the only
/// white fill; the all-red wordmark is the brand mark, never a fill.
/// With Reduce Motion, each sentence shows whole.
struct OnboardingView: View {
    let done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var intro = !Motion.uiTesting
    @State private var markShown = Motion.uiTesting
    @State private var page = 0
    @State private var lit = 0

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
            if intro {
                wordmark.transition(.opacity)
            } else {
                story.transition(.opacity)
            }
        }
        .task { await playIntro() }
        .task(id: page) { await light() }
    }

    // MARK: Intro

    /// The brand wordmark, the same letters as the splash, rising in one
    /// letter at a time.
    private var wordmark: some View {
        BrandWordmark(height: 56, shown: markShown ? 5 : 0,
                      animation: reduceMotion ? Motion.fade : Motion.glide,
                      reduceMotion: reduceMotion)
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
                HStack(spacing: Space.g1) {
                    ForEach(0..<pages.count, id: \.self) { i in
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.16))
                                Capsule().fill(Color.white).frame(width: geo.size.width * progress(i))
                            }
                        }
                        .frame(height: 4)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("Page \(page + 1) of \(pages.count)")
                Button("Skip", action: done)
                    .buttonStyle(.plain)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
                    .accessibilityIdentifier("skipOnboarding")
            }
            .padding(.top, Space.g2)

            sentence
                .padding(.top, Space.g8)

            Spacer(minLength: 0)

            // The page's one action, in the kit's inset primary (style D),
            // 16 from the screen's edges like every onboarding step.
            ActionButton(title: last ? "Continue" : "Next") {
                if last {
                    done()
                } else {
                    Feel.selection()
                    withAnimation(Motion.glide) { page += 1 }
                }
            }
            .accessibilityIdentifier(last ? "getStarted" : "glowNext")
            .padding(.horizontal, -Space.g3)
            .padding(.bottom, Space.g1)
        }
        .padding(.horizontal, Space.g4)
    }

    /// One Text, so the words wrap like a sentence. Lit words and their
    /// icons turn white; the rest wait in a dim grey.
    private var sentence: some View {
        var out = Text("")
        for (i, w) in words.enumerated() {
            let on = i < lit
            var piece = Text(w.text.uppercased()).foregroundStyle(on ? Color.white : Color.white.opacity(0.16))
            if let icon = w.icon {
                piece = Text("\(Text(Image(systemName: icon)).foregroundStyle(on ? Color.white : Color.white.opacity(0.16))) \(piece)")
            }
            out = Text("\(out)\(piece)\(i < words.count - 1 ? " " : "")")
        }
        return out
            .font(.displayHero)
            .lineSpacing(-2)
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
}
