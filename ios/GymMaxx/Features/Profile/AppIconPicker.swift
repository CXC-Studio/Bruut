import SwiftUI

/// Appearance (p-look): the app icon, then Strength levels and
/// Celebrations. The icon part (DESIGN.md, "App icon"): the picked icon as the
/// hero, its name where the verdict sits and the icon where the score
/// sits, its rule as the sentence ("1 more record and it's yours.", "In
/// use." in green), its progress as segments in the gauge's place, its
/// one line of character, then all nine in one grid with each one's state.
/// Tap an icon to pick it; an earned one not in use gets the one white
/// "Use Emerald". The unlock rules are `AppIconStore`'s. Icons are only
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
            PrfTitle(label: "Dark, always", title: "Appearance")
            PrfSection(title: "App icon", top: 18)
            VStack(alignment: .leading, spacing: 0) {
                IconHero(choice: shown, progress: progress, current: store.current == shown)
                    .sprintAnimation(Motion.fade, value: shown)
                IconGrid(all: all, progress: progress, current: store.current, picked: shown) { pick($0) }
                    .padding(.top, 20)
                action(shown, progress: progress)
            }
            .padding(.horizontal, 20)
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
        .alert("Couldn't change the icon", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("iOS didn't accept the change. Try again in a moment.")
        }
    }

    /// Earned and not in use: the one white "Use Emerald".
    @ViewBuilder private func action(_ choice: AppIconChoice, progress: IconProgress) -> some View {
        if store.current != choice, choice.unlock.isMet(by: progress) {
            if store.supported {
                Button { use(choice) } label: {
                    Text("Use \(choice.title)").frame(maxWidth: .infinity)
                }
                .buttonStyle(.sprint(.primary, .large))
                .disabled(switching)
                .accessibilityIdentifier("appIconUse")
                .padding(.top, 14)
            } else {
                Text("This iPhone can't change app icons.")
                    .font(HealthLook.why)
                    .foregroundStyle(Sprint.faint)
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

/// The picked icon: its name in Unbounded 56, the icon 62 at the right (a
/// lock on it while locked), its rule as the sentence, its progress as
/// segments with the count under them, and its line of character in grey.
private struct IconHero: View {
    let choice: AppIconChoice
    let progress: IconProgress
    let current: Bool

    var body: some View {
        let unlocked = choice.unlock.isMet(by: progress)
        let gold = choice == .gold
        let tint: Color = gold ? Sprint.gold : Sprint.green
        VStack(alignment: .leading, spacing: 0) {
            HealthHero(headline: HealthHeadline(text: choice.title), sentence: HealthSentence(sentence(unlocked: unlocked, gold: gold))) {
                IconTile(choice: choice, locked: !unlocked, size: 62)
                    .padding(.top, -4)
            }
            if let goal = choice.unlock.goal, goal > 1 {
                let have = min(goal, choice.unlock.have(progress))
                let fraction = unlocked ? 1 : choice.unlock.fraction(progress)
                VStack(alignment: .leading, spacing: 10) {
                    SegmentBar(fraction: fraction, count: min(goal, 12), fill: tint,
                               empty: Color.white.opacity(0.13), height: 12)
                    HStack {
                        Text(countWords(have: unlocked ? goal : have, goal: goal)).foregroundStyle(tint)
                        Spacer(minLength: Space.g2)
                        Text(unlocked ? "Earned" : "\(goal) to earn it").foregroundStyle(Color.white)
                    }
                    .font(HealthLook.gaugeLabel)
                    .tracking(0.76)
                    .textCase(.uppercase)
                    .lineLimit(1)
                }
                .padding(.top, 20)
            }
            Text(choice.line)
                .font(HealthLook.why)
                .foregroundStyle(Sprint.faint)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
            if !unlocked, let status = choice.unlock.status(progress) {
                Text(status)
                    .font(HealthLook.rowSub)
                    .foregroundStyle(HealthLook.footInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("appIcon-\(choice.rawValue)")
    }

    /// "In use." green; "Earned. It's yours to use."; "1 more record and
    /// it's yours." (the count gold for Gold, which is for records).
    private func sentence(unlocked: Bool, gold: Bool) -> Text {
        if current { return Text("In use.").foregroundStyle(Sprint.green) }
        if unlocked { return Text("Earned. It's yours to use.") }
        if let left = Self.left(choice.unlock, progress) {
            return Text("\(Text(left).foregroundStyle(gold ? Sprint.gold : Color.white)) and it's yours.")
        }
        return Text(choice.unlock.howTo + ".")
    }

    /// "11 weeks on target", "9 records", "38 workouts".
    private func countWords(have: Int, goal: Int) -> String {
        switch choice.unlock {
        case .records: "\(have) record\(have == 1 ? "" : "s")"
        case .workouts: "\(have) workout\(have == 1 ? "" : "s")"
        case .weekRun: "\(have) week\(have == 1 ? "" : "s") on target"
        case .everyMuscle: "\(have) of \(goal) muscles"
        default: "\(have) of \(goal)"
        }
    }

    /// "1 more record", "12 more workouts"; nil when it isn't a count.
    static func left(_ unlock: IconUnlock, _ p: IconProgress) -> String? {
        guard let goal = unlock.goal else { return nil }
        let n = max(0, goal - unlock.have(p))
        guard n > 0 else { return nil }
        switch unlock {
        case .records: return "\(n) more record\(n == 1 ? "" : "s")"
        case .workouts: return "\(n) more workout\(n == 1 ? "" : "s")"
        case .weekRun: return "\(n) more week\(n == 1 ? "" : "s") on target"
        case .everyMuscle: return "\(n) more muscle\(n == 1 ? "" : "s") this week"
        default: return nil
        }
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

// MARK: - The grid

/// All nine in one tile, three to a row: the icon 54 (dimmed with a lock
/// while locked, a white ring when picked), its name, and its state: "In
/// use" green, "Earned" grey, or what's left.
private struct IconGrid: View {
    let all: [AppIconChoice]
    let progress: IconProgress
    let current: AppIconChoice
    let picked: AppIconChoice
    let pick: (AppIconChoice) -> Void

    var body: some View {
        let earned = all.filter { $0.unlock.isMet(by: progress) }.count
        VStack(alignment: .leading, spacing: 0) {
            HealthTileHead(title: "Nine icons", trailing: HealthCounts.text([(earned, "earned")]))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 3), spacing: 0) {
                ForEach(all) { choice in cell(choice) }
            }
            .padding(.top, 4)
            .padding(.bottom, 8)
        }
        .padding(.horizontal, 16)
        .aheadTile()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("appIconGrid")
    }

    private func cell(_ choice: AppIconChoice) -> some View {
        let unlocked = choice.unlock.isMet(by: progress)
        let inUse = choice == current
        let state = inUse ? "In use" : unlocked ? "Earned" : IconHero.short(choice.unlock, progress)
        return Button { pick(choice) } label: {
            VStack(spacing: 7) {
                IconTile(choice: choice, locked: !unlocked, size: 54)
                    .padding(4.5)
                    .overlay {
                        if choice == picked {
                            RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Color.white, lineWidth: 2)
                        }
                    }
                Text(choice.title)
                    .font(HealthLook.rowSub.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                Text(state)
                    .font(HealthLook.change)
                    .foregroundStyle(inUse ? Sprint.green : unlocked ? Sprint.faint : HealthLook.footInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(.top, -3)
            }
            .frame(maxWidth: .infinity, minHeight: 112)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(choice.title), \(state)")
        .accessibilityAddTraits(choice == picked ? .isSelected : [])
        .accessibilityIdentifier("appIconCell-\(choice.rawValue)")
    }
}

/// An icon at `size` with the home screen's corner, dimmed with a small
/// lock on its corner while locked.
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
                        .foregroundStyle(Color.white)
                        .frame(width: 20, height: 20)
                        .background(Sprint.onPrimary, in: .circle)
                        .overlay { Circle().strokeBorder(Color.white.opacity(0.3), lineWidth: 1.3) }
                        .offset(x: 6, y: -6)
                }
            }
            .accessibilityHidden(true)
    }
}
