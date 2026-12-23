import SwiftUI

/// Appearance (p-look): the app icon, then Strength levels and
/// Celebrations. The icon part (DESIGN.md, "App icon"): the picked icon as the
/// hero, its name, where it stands in one line ("57 of 100 workouts" over a
/// bar, "In use" in green) and its line of character, then all nine in one
/// grid with each one's state. Tap an icon to pick it; an earned one not in
/// use gets the one "Use Emerald". The unlock rules are `AppIconStore`'s. Icons are only
/// ever earned by training, never sold.
struct AppIconPicker: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var store = AppIconStore.shared
    /// The icon picked in the grid.
    @State private var focus: AppIconChoice?
    @State private var switching = false
    @State private var failed = false
    /// Read when the screen appears, not in `init` (Settings builds this
    /// view on every redraw) or `body` (it walks the log, the sets and the
    /// badges, too much to redo on every tap).
    @State private var counted: IconProgress?
    @AppStorage("hideStrengthLevels") private var hideLevels = false
    @AppStorage(Feel.celebrationsKey) private var celebrations = true

    private let all = AppIconChoice.allCases

    init() {
        _focus = State(initialValue: AppIconStore.shared.current)
    }

    /// The screenshot walk opens on the first icon still to earn, as the
    /// mockup shows Emerald, else the first earned one not in use.
    private static func staged(_ store: AppIconStore, progress: IconProgress) -> AppIconChoice? {
        guard Motion.uiTesting, UserDefaults.standard.string(forKey: "screen") == "iconPicker" else { return nil }
        let all = AppIconChoice.allCases
        return all.first { !$0.unlock.isMet(by: progress) } ?? all.first { $0 != store.current }
    }

    var body: some View {
        let progress = counted ?? IconProgress(workouts: 0, records: 0)
        let shown = focus ?? store.current
        PrfPage(title: "Appearance", id: "appearancePage") {
            PrfTitle(title: "Appearance")
            PrfSection(title: "App icon", top: 18)
            VStack(alignment: .leading, spacing: 0) {
                IconHero(choice: shown, progress: progress, current: store.current == shown)
                    .sprintAnimation(Motion.fade, value: shown)
                IconGrid(all: all, progress: progress, current: store.current, picked: shown) { pick($0) }
                    .padding(.top, 20)
                action(shown, progress: progress)
            }
            .modifier(PrfGutter())
            PrfNote(text: "Earned by training, never sold", top: 16)
            PrfSection(title: "Show")
            PrfSwitchRow(title: "Strength levels", isOn: Binding(get: { !hideLevels }, set: { hideLevels = !$0 }),
                         id: "settingsStrengthLevels")
            PrfSwitchRow(title: "Celebrations", isOn: $celebrations, last: true, id: "settingsCelebrations")
        }
        .onAppear {
            let progress = store.progress
            counted = progress
            if let choice = Self.staged(store, progress: progress) { focus = choice }
        }
        .alert("Couldn’t change the icon", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("iOS didn’t accept the change. Try again in a moment.")
        }
    }

    /// Earned and not in use: the one "Use Emerald".
    @ViewBuilder private func action(_ choice: AppIconChoice, progress: IconProgress) -> some View {
        if store.current != choice, choice.unlock.isMet(by: progress) {
            if store.supported {
                Button { use(choice) } label: {
                    Text("Use \(choice.title)").frame(maxWidth: .infinity)
                }
                .buttonStyle(BruutSecondaryStyle(height: 48, strong: true))
                .disabled(switching)
                .accessibilityIdentifier("appIconUse")
                .padding(.top, 14)
            } else {
                PrgNote(text: "This iPhone can’t change app icons.")
                    .padding(.top, 14)
            }
        }
    }

    private func pick(_ choice: AppIconChoice) {
        guard choice != focus else { return }
        Feel.selection()
        Motion.perform(Motion.glide, reduceMotion: reduceMotion) { focus = choice }
    }

    private func use(_ choice: AppIconChoice) {
        guard !switching else { return }
        switching = true
        Task {
            let ok = await store.choose(choice)
            switching = false
            if ok { Feel.success() } else { failed = true }
        }
    }
}

// MARK: - The hero

/// The picked icon: its name, where it stands, the icon at the right (a
/// lock on it while locked), a bar while it's being earned, and its line of
/// character in grey.
private struct IconHero: View {
    let choice: AppIconChoice
    let progress: IconProgress
    let current: Bool
    @Environment(\.prfMetrics) private var m
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let unlocked = choice.unlock.isMet(by: progress)
        let size: CGFloat = m.small ? 20 : 22
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text.tight(choice.title, -0.03 * size)
                        .font(BruutFont.wide(size, type))
                        .foregroundStyle(BruutColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(current ? "In use" : AppIconWords.standing(choice.unlock, progress))
                        .font(BruutFont.text(15, .medium, type))
                        .foregroundStyle(current ? BruutColor.green : BruutColor.grey1)
                        .monospacedDigit()
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                IconTile(choice: choice, locked: !unlocked, size: 62)
            }
            if !unlocked {
                BruutMeter(fraction: choice.unlock.fraction(progress), color: choice == .gold ? BruutColor.gold : BruutColor.text)
                    .padding(.top, 14)
            }
            PrgNote(text: choice.line)
                .padding(.top, unlocked ? 8 : 12)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("appIcon-\(choice.rawValue)")
    }

    /// A locked icon's state in the grid: "1 more week", "4 more workouts",
    /// "Top lift badge".
    static func short(_ unlock: IconUnlock, _ p: IconProgress) -> String {
        if let goal = unlock.goal {
            let n = max(0, goal - unlock.have(p))
            switch unlock {
            case .records: return "\(n) more record\(n == 1 ? "" : "s")"
            case .workouts: return "\(n) more workout\(n == 1 ? "" : "s")"
            case .weekRun: return "\(n) more week\(n == 1 ? "" : "s")"
            case .everyMuscle: return "\(n) muscle\(n == 1 ? "" : "s") to go"
            default: break
            }
        }
        return unlock.howTo
    }
}

/// Where an icon stands, in one line: "57 of 100 workouts" while it's being
/// earned, how it was earned once it's yours.
enum AppIconWords {
    static func standing(_ unlock: IconUnlock, _ p: IconProgress) -> String {
        guard !unlock.isMet(by: p), let goal = unlock.goal, goal > 1 else {
            return unlock.isMet(by: p) ? unlock.earned : unlock.status(p) ?? unlock.howTo
        }
        let count = "\(min(goal, unlock.have(p))) of \(goal)"
        switch unlock {
        case .records: return count + " records"
        case .workouts: return count + " workouts"
        case .weekRun: return count + " weeks running"
        case .everyMuscle: return count + " muscles in 7 days"
        case .always, .topRung: return unlock.howTo
        }
    }
}

// MARK: - The grid

/// All nine on one card, three to a row: the icon 54 (dimmed with a lock
/// while locked, a white ring when picked), its name, and its state: "In
/// use" green, "Earned" grey, or what's left.
private struct IconGrid: View {
    let all: [AppIconChoice]
    let progress: IconProgress
    let current: AppIconChoice
    let picked: AppIconChoice
    let pick: (AppIconChoice) -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let earned = all.filter { $0.unlock.isMet(by: progress) }.count
        VStack(alignment: .leading, spacing: 0) {
            PrgCardLabel(label: "Nine icons", note: "\(earned) earned")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: 3), spacing: 0) {
                ForEach(all) { choice in cell(choice) }
            }
            .padding(.top, 6)
        }
        .padding(.top, 14)
        .padding(.bottom, 8)
        .padding(.horizontal, 16)
        .bruutSurface()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("appIconGrid")
    }

    private func cell(_ choice: AppIconChoice) -> some View {
        let unlocked = choice.unlock.isMet(by: progress)
        let inUse = choice == current
        let state = inUse ? "In use" : unlocked ? "Earned" : IconHero.short(choice.unlock, progress)
        return Button { pick(choice) } label: {
            VStack(spacing: 6) {
                IconTile(choice: choice, locked: !unlocked, size: 54)
                    .padding(4.5)
                    .overlay {
                        if choice == picked {
                            RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(BruutColor.text, lineWidth: 2)
                        }
                    }
                VStack(spacing: 1) {
                    Text(choice.title)
                        .font(BruutFont.text(13, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(state)
                        .font(BruutFont.text(11, .medium, type))
                        .foregroundStyle(inUse ? BruutColor.green : BruutColor.grey2)
                        .monospacedDigit()
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                }
            }
            // The icons in a row start level, whatever their words take.
            .frame(maxWidth: .infinity, minHeight: 112, alignment: .top)
            .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle())
        .accessibilityLabel("\(choice.title), \(state)")
        .accessibilityAddTraits(choice == picked ? .isSelected : [])
        .accessibilityIdentifier("appIconCell-\(choice.rawValue)")
    }
}

/// An icon at `size` with the home screen's corner, dimmed with a small
/// lock inside its corner while locked, clear of the picked ring.
private struct IconTile: View {
    let choice: AppIconChoice
    let locked: Bool
    var size: CGFloat = 54

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.235, style: .continuous)
        Image(choice.preview)
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .clipShape(shape)
            .overlay { shape.strokeBorder(Color.white.opacity(0.12), lineWidth: 1) }
            .opacity(locked ? 0.5 : 1)
            .overlay(alignment: .topTrailing) {
                if locked {
                    Image(systemName: "lock.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(BruutColor.text)
                        .dynamicTypeSize(.large)
                        .frame(width: 20, height: 20)
                        .background(BruutColor.page, in: .circle)
                        .padding(4)
                }
            }
            .accessibilityHidden(true)
    }
}
