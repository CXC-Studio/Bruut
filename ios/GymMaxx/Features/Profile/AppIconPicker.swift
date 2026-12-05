import SwiftUI

/// Settings > App icon: Bruut's icons as a carousel, each on a simply
/// drawn phone at its real home-screen size (60 pt). Swipe between them:
/// they snap into place with a selection tick, and the dots under them say
/// where you are. Under the phone, one board: the icon's name, one line of
/// character, then its state. The one in use says so in green. A locked one
/// shows the closing ring at your real progress and what earns it. An
/// earned one that isn't in use gets the screen's one action, "USE
/// IRON". Icons are only ever earned by training, never sold.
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

    var body: some View {
        let progress = counted ?? IconProgress(workouts: 0, records: 0)
        let shown = focus ?? store.current
        ScrollView {
            VStack(spacing: Space.g3) {
                carousel(progress: progress, shown: shown)
                PageDots(count: all.count, index: all.firstIndex(of: shown) ?? 0) { move(to: all[$0]) }
                IconBoard(choice: shown, progress: progress, current: store.current == shown,
                          supported: store.supported, switching: switching) { use(shown) }
                    .sprintAnimation(Motion.fade, value: shown)
                    .padding(.horizontal, Space.gutter)
                Text("Earn new icons by training. They're never for sale.")
                    .tSub()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Space.gutter + Space.g1)
            }
            .padding(.top, Space.g2)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .bruutBackground()
        .navigationTitle("App icon")
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { counted = store.progress }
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
                                .opacity(phase.isIdentity ? 1 : 0.4)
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
        .safeAreaPadding(.horizontal, 52)
        .frame(height: IconPhone.visible)
        .overlay(alignment: .bottom) { BoardRule().padding(.horizontal, Space.gutter) }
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

// MARK: - The board under the phone

/// The icon's name as the board's tag, its line of character, then one
/// state: IN USE in green; a locked icon's goal in white with the closing
/// ring at your real count; an earned one in white with the closed ring,
/// and the USE action at the board's foot.
private struct IconBoard: View {
    let choice: AppIconChoice
    let progress: IconProgress
    let current: Bool
    let supported: Bool
    let switching: Bool
    let use: () -> Void

    var body: some View {
        let unlocked = choice.unlock.isMet(by: progress)
        Board(choice.title) {
            Text(unlocked ? "Earned" : "Locked").boardTag(14).foregroundStyle(Sprint.muted)
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                Text(choice.line)
                    .font(.body)
                    .foregroundStyle(StateTone.line)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(14)
                BoardRule()
                state(unlocked: unlocked)
                foot(unlocked: unlocked)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("appIcon-\(choice.rawValue)")
    }

    @ViewBuilder private func state(unlocked: Bool) -> some View {
        if current {
            StateHeadline(kind: .trained, title: "In use", line: "On your Home Screen now", size: .compact)
        } else if unlocked {
            StateHeadline(kind: .open, title: "Earned", line: choice.unlock.earned, size: .compact,
                          mark: .ring(progress: 1))
        } else {
            StateHeadline(kind: .open, title: choice.unlock.howTo, line: choice.unlock.status(progress), size: .compact,
                          mark: .ring(progress: choice.unlock.fraction(progress), value: choice.unlock.ringValue(progress)))
        }
    }

    @ViewBuilder private func foot(unlocked: Bool) -> some View {
        if unlocked, !current {
            if supported {
                ActionButton(title: "Use \(choice.title)", trailing: .check, action: use)
                    .disabled(switching)
                    .accessibilityIdentifier("appIconUse")
            } else {
                Text("This iPhone can't change app icons.")
                    .tSub()
                    .padding(.horizontal, 14)
                    .padding(.bottom, 14)
            }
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
