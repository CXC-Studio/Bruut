import SwiftUI

/// Settings > App icon: the main icon and the ones you earn by training,
/// on one board under the inline title. The icon in use has a white
/// outline and a white check; locked icons say how to earn them and how
/// far along you are, from your real workout log. None are sold.
struct AppIconPicker: View {
    @State private var store = AppIconStore.shared
    @State private var failed = false

    var body: some View {
        let progress = store.progress
        let all = AppIconChoice.allCases
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g3) {
                Text("Earn new icons by training. They're never for sale.")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Space.g1)

                BoardGroup(title: "Icons",
                           foot: store.supported ? nil : "This iPhone can't change app icons.") {
                    ForEach(Array(all.enumerated()), id: \.element) { i, choice in
                        row(choice, progress: progress, divider: i < all.count - 1)
                    }
                }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .bruutBackground()
        .navigationTitle("App icon")
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .alert("Couldn't change the icon", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("iOS didn't accept the change. Try again in a moment.")
        }
    }

    @ViewBuilder
    private func row(_ choice: AppIconChoice, progress: IconProgress, divider: Bool) -> some View {
        let unlocked = choice.unlock.isMet(by: progress)
        let selected = store.current == choice
        if unlocked {
            Button {
                guard !selected else { return }
                Task {
                    let ok = await store.choose(choice)
                    if ok { Feel.selection() } else { failed = true }
                }
            } label: {
                IconRow(choice: choice, unlocked: true, selected: selected, progress: progress, divider: divider) {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(selected ? Color.white : Sprint.faint)
                        .contentTransition(.symbolEffect(.replace))
                        .accessibilityHidden(true)
                }
            }
            .pressFeel()
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("appIcon-\(choice.rawValue)")
        } else {
            IconRow(choice: choice, unlocked: false, selected: false, progress: progress, divider: divider) {
                Image(systemName: "lock.fill")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Sprint.faint)
                    .accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(choice.title), locked. \(choice.unlock.howTo). \(choice.unlock.status(progress) ?? "")")
            .accessibilityIdentifier("appIcon-\(choice.rawValue)")
        }
    }
}

/// One icon on the board: the preview (a white outline when it's the one
/// in use), its name, how to earn it and a white progress bar, and a mark
/// on the right.
private struct IconRow<Mark: View>: View {
    let choice: AppIconChoice
    let unlocked: Bool
    let selected: Bool
    let progress: IconProgress
    let divider: Bool
    @ViewBuilder var mark: Mark

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 13.5, style: .continuous)
        HStack(spacing: Space.g3) {
            Image(choice.preview)
                .resizable()
                .interpolation(.high)
                .frame(width: 60, height: 60)
                .clipShape(shape)
                .overlay {
                    shape.strokeBorder(selected ? Color.white : Color.white.opacity(0.08), lineWidth: selected ? 2 : 1)
                }
                .opacity(unlocked ? 1 : 0.4)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Space.g1) {
                Text(choice.title).tTitle().foregroundStyle(Color.white)
                Text(choice.unlock.howTo).tSub()
                    .fixedSize(horizontal: false, vertical: true)
                if let status = choice.unlock.status(progress) {
                    HStack(spacing: Space.g2) {
                        ProgressBar(value: choice.unlock.fraction(progress), tint: Color.white)
                            .frame(maxWidth: 120)
                        Text(status).tCap().monospacedDigit()
                    }
                    .padding(.top, 2)
                }
            }
            Spacer(minLength: Space.g2)
            mark
        }
        .padding(.horizontal, 14)
        .padding(.vertical, Space.g3)
        .overlay(alignment: .bottom) {
            if divider { BoardRule().padding(.leading, 14) }
        }
        .contentShape(.rect)
    }
}
