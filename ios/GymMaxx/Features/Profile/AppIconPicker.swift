import SwiftUI

/// App icon, from Profile (DESIGN.md, "App icon"): Bruut's icons as a
/// carousel, each on a drawn phone at its real home-screen size, the
/// neighbours smaller and fainter, all fading into a hairline. The dots say
/// where you are. Under it the name in Unbounded 48, one line of
/// character, then the state: a locked icon says what's left in one
/// sentence over a ten-segment bar (gold only for Gold, which is for
/// records); an earned one not in use gets the one white "Use Blackout";
/// the one in use says "In use" in green. Icons are only ever earned by
/// training, never sold.
struct AppIconPicker: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var store = AppIconStore.shared
    /// The icon the carousel has settled on.
    @State private var focus: AppIconChoice?
    @State private var switching = false
    @State private var failed = false
    /// Read when the screen appears, not in `init` (Settings builds this
    /// view on every redraw) or `body` (it walks the log, the sets and the
    /// badges, too much to redo on every swipe).
    @State private var counted: IconProgress?

    private let all = AppIconChoice.allCases

    init() {
        _focus = State(initialValue: AppIconStore.shared.current)
    }

    /// The screenshot walk opens on the first icon still to earn, as the
    /// mockup shows Gold, else the first earned one not in use.
    private static func staged(_ store: AppIconStore, progress: IconProgress) -> AppIconChoice? {
        guard Motion.uiTesting, UserDefaults.standard.string(forKey: "screen") == "iconPicker" else { return nil }
        let all = AppIconChoice.allCases
        return all.first { !$0.unlock.isMet(by: progress) } ?? all.first { $0 != store.current }
    }

    var body: some View {
        let progress = counted ?? IconProgress(workouts: 0, records: 0)
        let shown = focus ?? store.current
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackHeader(title: "App icon")
                    .padding(.horizontal, Space.gutter)
                    .padding(.bottom, Space.g3)
                carousel(progress: progress, shown: shown)
                PageDots(count: all.count, index: all.firstIndex(of: shown) ?? 0) { move(to: all[$0]) }
                    .frame(maxWidth: .infinity)
                IconBoard(choice: shown, progress: progress, current: store.current == shown,
                          supported: store.supported, switching: switching) { use(shown) }
                    .sprintAnimation(Motion.fade, value: shown)
                    .padding(.horizontal, Space.gutter)
                    .padding(.top, Space.g3)
                Text("Earn new icons by training. They're never for sale.")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Sprint.faint)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, Space.gutter)
                    .padding(.top, Space.g6)
            }
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .aheadPage()
        .onAppear {
            let progress = store.progress
            counted = progress
            if let choice = Self.staged(store, progress: progress) { focus = choice }
        }
        .onChange(of: focus) { old, new in
            // A tick as each icon settles, not on the first layout.
            if old != nil, new != nil, old != new { Feel.selection() }
        }
        .alert("Couldn't change the icon", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("iOS didn't accept the change. Try again in a moment.")
        }
    }

    /// The phones, one per icon, snapping into the middle with the next
    /// ones peeking in at the edges. VoiceOver reads it as one adjustable
    /// control: swipe up or down for the next icon.
    private func carousel(progress: IconProgress, shown: AppIconChoice) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: Space.g3) {
                ForEach(all) { choice in
                    IconPhone(choice: choice, locked: !choice.unlock.isMet(by: progress))
                        .containerRelativeFrame(.horizontal)
                        .scrollTransition(axis: .horizontal) { content, phase in
                            content
                                .scaleEffect(phase.isIdentity ? 1 : 0.9, anchor: .top)
                                .opacity(phase.isIdentity ? 1 : 0.45)
                        }
                        .id(choice)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $focus)
        // Each phone is the width less these, so the next ones peek in.
        .safeAreaPadding(.horizontal, 70)
        .frame(height: IconPhone.visible)
        // The phones fade into the hairline.
        .mask {
            LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.72),
                                   .init(color: .black.opacity(0), location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
        .overlay(alignment: .bottom) { TileRule() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("App icon")
        .accessibilityValue("\(shown.title), \((all.firstIndex(of: shown) ?? 0) + 1) of \(all.count)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: step(from: shown, by: 1)
            case .decrement: step(from: shown, by: -1)
            @unknown default: break
            }
        }
        .accessibilityIdentifier("appIconCarousel")
    }

    private func step(from choice: AppIconChoice, by delta: Int) {
        guard let i = all.firstIndex(of: choice), all.indices.contains(i + delta) else { return }
        move(to: all[i + delta])
    }

    private func move(to choice: AppIconChoice) {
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

// MARK: - Under the phone

/// The icon's name in Unbounded 48, its line of character, then over a
/// hairline one state: "In use" in green; earned, the one white "Use
/// Blackout"; locked, what's left in one sentence, a ten-segment bar and
/// where you are.
private struct IconBoard: View {
    let choice: AppIconChoice
    let progress: IconProgress
    let current: Bool
    let supported: Bool
    let switching: Bool
    let use: () -> Void

    var body: some View {
        let unlocked = choice.unlock.isMet(by: progress)
        VStack(alignment: .leading, spacing: 0) {
            Text(choice.title)
                .wide(.title)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            Text(choice.line)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Sprint.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Space.g1)
            TileRule()
                .padding(.vertical, Space.g4)
            state(unlocked: unlocked)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("appIcon-\(choice.rawValue)")
    }

    @ViewBuilder private func state(unlocked: Bool) -> some View {
        if current {
            Label("In use", systemImage: "checkmark")
                .font(HealthLook.sentence)
                .foregroundStyle(Sprint.done)
                .accessibilityIdentifier("appIconInUse")
        } else if unlocked {
            if supported {
                Button { use() } label: {
                    Text("Use \(choice.title)").frame(maxWidth: .infinity)
                }
                .buttonStyle(.sprint(.primary, .large))
                .disabled(switching)
                .accessibilityIdentifier("appIconUse")
                Text(choice.unlock.earned)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Space.g2)
            } else {
                Text("This iPhone can't change app icons.")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Sprint.muted)
            }
        } else {
            let gold = choice == .gold
            let tint: Color = gold ? Sprint.gold : Color.white
            VStack(alignment: .leading, spacing: Space.g3) {
                if let left = Self.left(choice.unlock, progress) {
                    Text("\(Text(left).foregroundStyle(tint).fontWeight(.heavy)) and it's yours.")
                        .font(HealthLook.sentence)
                        .foregroundStyle(Color.white.opacity(0.86))
                } else {
                    Text(choice.unlock.howTo)
                        .font(HealthLook.sentence)
                        .foregroundStyle(tint)
                }
                SegmentBar(fraction: choice.unlock.fraction(progress), count: 10, fill: tint,
                           empty: Color.white.opacity(0.13), height: 12)
                if let status = choice.unlock.status(progress) {
                    Text(status)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Sprint.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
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
}

// MARK: - The phone

/// One icon on Bruut's own phone: the body in control grey, a black screen
/// with the island and the status bar, and a home screen of faint
/// placeholders around the icon, which sits at its real size with the
/// app's name under it. Only the top of the phone shows; the rest runs
/// below the carousel's rule. A locked icon is dimmed, with a lock.
private struct IconPhone: View {
    let choice: AppIconChoice
    let locked: Bool

    /// How much of the phone shows.
    static let visible: CGFloat = 300
    /// The icon's real size on the Home Screen.
    static let icon: CGFloat = 60
    /// The icon mask's corner at 60 pt.
    static let iconCorner: CGFloat = 13.5

    var body: some View {
        ZStack(alignment: .top) {
            PhoneButtons().fill(Sprint.s2)
            PhoneBody(inset: 3).fill(Sprint.s2)
            PhoneBody(inset: 8).fill(Sprint.bg)
            PhoneIsland().fill(Color.black)
                .frame(width: 92, height: 27)
                .padding(.top, 18)
            screen
                .padding(.horizontal, 22)
                .padding(.top, 20)
        }
        .frame(height: Self.visible + 80)
        .frame(height: Self.visible, alignment: .top)
        .clipped()
        .accessibilityHidden(true)
    }

    /// The status bar, then three rows of three: the icon in the middle of
    /// the second row, placeholders around it.
    private var screen: some View {
        VStack(spacing: 18) {
            StatusBar()
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<3, id: \.self) { col in
                        cell(real: row == 1 && col == 1)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    @ViewBuilder private func cell(real: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: Self.iconCorner, style: .continuous)
        VStack(spacing: 6) {
            if real {
                Image(choice.preview)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: Self.icon, height: Self.icon)
                    .clipShape(shape)
                    .overlay { shape.strokeBorder(Color.white.opacity(0.08), lineWidth: 1) }
                    .opacity(locked ? 0.45 : 1)
                    .overlay(alignment: .topTrailing) { if locked { LockBadge().offset(x: 7, y: -7) } }
                Text("Bruut")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
            } else {
                shape.fill(Color.white.opacity(0.06))
                    .frame(width: Self.icon, height: Self.icon)
                Capsule().fill(Color.white.opacity(0.06))
                    .frame(width: 30, height: 5)
                    .padding(.vertical, 4)
            }
        }
    }
}

/// The phone's status bar: the time on the left, the usual three glyphs
/// on the right, in white, around the island.
private struct StatusBar: View {
    var body: some View {
        HStack(spacing: 5) {
            Text("9:41")
                .font(.caption.weight(.semibold))
                .monospacedDigit()
            Spacer(minLength: 0)
            Image(systemName: "cellularbars")
            Image(systemName: "wifi")
            Image(systemName: "battery.100")
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(Color.white)
        .padding(.horizontal, 10)
        .frame(height: 27)
    }
}

/// A small lock on a locked icon's corner.
private struct LockBadge: View {
    var body: some View {
        Image(systemName: "lock.fill")
            .font(.caption2.weight(.bold))
            .foregroundStyle(Color.white)
            .frame(width: 22, height: 22)
            .background(Sprint.s2, in: .circle)
            .overlay { Circle().strokeBorder(Color.black, lineWidth: 2) }
    }
}

// MARK: - Page dots

/// Where the carousel is: one dot per icon, the current one a white pill.
/// A tap on a dot goes to that icon. VoiceOver uses the carousel instead.
private struct PageDots: View {
    let count: Int
    let index: Int
    let pick: (Int) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { i in
                Capsule()
                    .fill(i == index ? Color.white : Color.white.opacity(0.22))
                    .frame(width: i == index ? 18 : 7, height: 7)
                    .frame(width: 26, height: Space.minHit)
                    .contentShape(.rect)
                    .onTapGesture { pick(i) }
            }
        }
        .sprintAnimation(Motion.snap, value: index)
        .accessibilityHidden(true)
    }
}

// MARK: - Shapes

/// The phone's body: a rounded slab in the proportions of a current
/// iPhone (corner about 14% of the width), `inset` points in from the
/// frame on every side.
nonisolated struct PhoneBody: Shape {
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        let corner = max(0, rect.width * 0.14 - inset)
        return Path(roundedRect: r, cornerRadius: corner, style: .continuous)
    }
}

/// The island at the top of the screen.
nonisolated struct PhoneIsland: Shape {
    func path(in rect: CGRect) -> Path {
        Path(roundedRect: rect, cornerRadius: rect.height / 2, style: .continuous)
    }
}

/// The side buttons, standing just proud of the body: the action button
/// and the two volume keys on the left, the side button on the right.
nonisolated struct PhoneButtons: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w: CGFloat = 4
        let left: [(CGFloat, CGFloat)] = [(96, 28), (146, 52), (210, 52)]
        for (y, h) in left {
            p.addRoundedRect(in: CGRect(x: rect.minX, y: rect.minY + y, width: w, height: h),
                             cornerSize: CGSize(width: 1.5, height: 1.5))
        }
        p.addRoundedRect(in: CGRect(x: rect.maxX - w, y: rect.minY + 166, width: w, height: 84),
                         cornerSize: CGSize(width: 1.5, height: 1.5))
        return p
    }
}
