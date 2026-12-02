import SwiftUI

/// Settings > App icon: the main icon and the ones you earn by training.
/// Locked icons say how to earn them and how far along you are, from your
/// real workout log. None are sold.
struct AppIconPicker: View {
    @State private var store = AppIconStore.shared
    @State private var failed = false

    var body: some View {
        let progress = store.progress
        let all = AppIconChoice.allCases
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g5) {
                VStack(alignment: .leading, spacing: Space.g2) {
                    Text("App icon").tXL().lineLimit(1).minimumScaleFactor(0.7)
                    Text("Earn new icons by training. They're never for sale.").tSub()
                }

                ListCard {
                    ForEach(Array(all.enumerated()), id: \.element) { i, choice in
                        row(choice, progress: progress, divider: i < all.count - 1)
                    }
                }

                if !store.supported {
                    Text("This iPhone can't change app icons.").tSub()
                }
            }
            .sprintScreen()
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: store.current)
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
                Task {
                    let ok = await store.choose(choice)
                    if !ok { failed = true }
                }
            } label: {
                Row(divider: divider) {
                    label(choice, unlocked: true, progress: progress)
                } trailing: {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(selected ? Sprint.coral : Sprint.faint)
                        .accessibilityHidden(true)
                }
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("appIcon-\(choice.rawValue)")
        } else {
            Row(divider: divider) {
                label(choice, unlocked: false, progress: progress)
            } trailing: {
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

    private func label(_ choice: AppIconChoice, unlocked: Bool, progress: IconProgress) -> some View {
        let shape = RoundedRectangle(cornerRadius: 13.5, style: .continuous)
        return HStack(spacing: Space.g3) {
            Image(choice.preview)
                .resizable()
                .interpolation(.high)
                .frame(width: 60, height: 60)
                .clipShape(shape)
                .overlay { shape.strokeBorder(Color.white.opacity(0.08), lineWidth: 1) }
                .opacity(unlocked ? 1 : 0.4)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Space.g1) {
                Text(choice.title).tTitle()
                Text(choice.unlock.howTo).tSub()
                if let status = choice.unlock.status(progress) {
                    HStack(spacing: Space.g2) {
                        ProgressBar(value: choice.unlock.fraction(progress),
                                    tint: choice == .gold ? Sprint.gold : Sprint.coral)
                            .frame(maxWidth: 120)
                        Text(status).tCap().monospacedDigit()
                    }
                    .padding(.top, 2)
                }
            }
        }
        .padding(.vertical, Space.g2)
    }
}
