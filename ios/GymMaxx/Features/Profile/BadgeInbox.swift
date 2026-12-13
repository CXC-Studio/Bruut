import SwiftUI

// The earn moment. When a badge is newly earned from real data, it waits in
// the inbox until a screen that shows badges opens (Profile, Steps, the Done
// screen once it adds `.badgeMoments`), then lands once: the medal drops and
// turns once into place with one haptic, a fade under Reduce Motion. It is
// never shown over logging, and each badge is shown once ("seen" is saved).
//
// So that an existing log doesn't fire a stack of moments the first time
// this runs, a badge only gets a moment when it was earned on or after the
// day the inbox first looked (less two days); older ones are marked seen
// quietly. Nothing here runs under -uiTesting.

@Observable
final class BadgeInbox {
    static let shared = BadgeInbox()

    static let seenKey = "badgeInbox.seen"
    static let sinceKey = "badgeInbox.since"
    static let ledgerKey = "badgeInbox.ledger"

    /// Where the inbox keeps its state. Tests point it at a suite of their own.
    @ObservationIgnored var defaults: UserDefaults = .standard {
        didSet { load() }
    }

    /// Earned and not yet shown, oldest first.
    private(set) var pending: [BadgeInfo] = []
    /// Windowed awards once earned (see `StepAwards.windowed`).
    private(set) var remembered: [String: BadgeMemory] = [:]
    @ObservationIgnored private var seen: Set<String> = []
    @ObservationIgnored private var since: Date?

    init() { load() }

    private func load() {
        seen = Set(defaults.stringArray(forKey: Self.seenKey) ?? [])
        since = (defaults.object(forKey: Self.sinceKey) as? Double).map { Date(timeIntervalSince1970: $0) }
        var out: [String: BadgeMemory] = [:]
        for (id, value) in (defaults.dictionary(forKey: Self.ledgerKey) ?? [:]) {
            guard let d = value as? [String: Any], let t = d["t"] as? Double,
                  let text = d["text"] as? String, let short = d["short"] as? String else { continue }
            out[id] = BadgeMemory(date: Date(timeIntervalSince1970: t), text: text, short: short)
        }
        remembered = out
        pending = []
    }

    /// Looks at a screen's badges, worked out from real data: queues the
    /// ones newly earned and keeps windowed ones once earned.
    func sync(_ badges: [BadgeInfo], now: Date = .now) {
        guard !Motion.uiTesting else { return }
        let start: Date
        if let since {
            start = since
        } else {
            start = now
            since = now
            defaults.set(now.timeIntervalSince1970, forKey: Self.sinceKey)
        }
        if NotificationPlanner.isSuppressed {
            markSeen(badges.filter { !$0.locked }.map(\.id))
            remember(badges.filter { StepAwards.windowed.contains($0.id) && !$0.locked })
            return
        }
        let cutoff = start.addingTimeInterval(-2 * 86_400)
        var quietly: [String] = []
        for b in badges where !b.locked && !seen.contains(b.id) && !pending.contains(where: { $0.id == b.id }) {
            if let on = b.earnedOn, on >= cutoff {
                pending.append(b)
            } else {
                quietly.append(b.id)
            }
        }
        pending.sort { ($0.earnedOn ?? .distantPast) < ($1.earnedOn ?? .distantPast) }
        if !quietly.isEmpty { markSeen(quietly) }
        remember(badges.filter { StepAwards.windowed.contains($0.id) && !$0.locked })
    }

    /// The next moment to show among `badges`, if any.
    func next(among badges: [BadgeInfo]) -> BadgeInfo? {
        let ids = Set(badges.map(\.id))
        return pending.first { ids.contains($0.id) }
    }

    /// How many more are waiting among `badges` after `id`.
    func waiting(among badges: [BadgeInfo], after id: String) -> Int {
        let ids = Set(badges.map(\.id))
        return pending.filter { ids.contains($0.id) && $0.id != id }.count
    }

    func markSeen(_ ids: [String]) {
        seen.formUnion(ids)
        pending.removeAll { ids.contains($0.id) }
        defaults.set(Array(seen).sorted(), forKey: Self.seenKey)
    }

    private func remember(_ earned: [BadgeInfo]) {
        var changed = false
        for b in earned where remembered[b.id] == nil {
            guard let on = b.earnedOn, let text = b.earned else { continue }
            remembered[b.id] = BadgeMemory(date: on, text: text, short: b.earnedShort ?? "")
            changed = true
        }
        guard changed else { return }
        var out: [String: Any] = [:]
        for (id, m) in remembered { out[id] = ["t": m.date.timeIntervalSince1970, "text": m.text, "short": m.short] }
        defaults.set(out, forKey: Self.ledgerKey)
    }
}

// MARK: - Showing it

extension View {
    /// Shows the earn moment for any of `badges` newly earned, once `ready`
    /// (the data they come from has loaded). For screens that show badges,
    /// never for the logger. The Done screen's hook is this one line:
    /// `.badgeMoments(LiftBadge.all.map(\.info), ready: true)`.
    func badgeMoments(_ badges: [BadgeInfo], ready: Bool = true) -> some View {
        modifier(BadgeMoments(badges: badges, ready: ready))
    }
}

struct BadgeMoments: ViewModifier {
    let badges: [BadgeInfo]
    let ready: Bool
    @State private var inbox = BadgeInbox.shared
    @State private var showing: BadgeInfo?
    @State private var more = 0

    /// Changes when what's earned changes.
    private var key: String { "\(ready)|" + badges.filter { !$0.locked }.map(\.id).joined(separator: ",") }

    func body(content: Content) -> some View {
        content
            .task(id: key) {
                guard ready, !Motion.uiTesting else { return }
                inbox.sync(badges)
                // Let the screen land first.
                try? await Task.sleep(for: .milliseconds(650))
                guard !Task.isCancelled else { return }
                present()
            }
            .fullScreenCover(item: $showing) { b in
                EarnMomentView(info: b, more: more) {
                    var t = Transaction()
                    t.disablesAnimations = true
                    withTransaction(t) { showing = nil }
                    // The next one, if several came at once.
                    Task {
                        try? await Task.sleep(for: .milliseconds(400))
                        present()
                    }
                }
                .presentationBackground(.clear)
            }
    }

    private func present() {
        guard !NotificationPlanner.isSuppressed, showing == nil, let next = inbox.next(among: badges) else { return }
        more = inbox.waiting(among: badges, after: next.id)
        inbox.markSeen([next.id])
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) { showing = next }
    }
}

/// The moment itself: the screen dims, the medal drops in from above and
/// turns once as it lands, with one haptic; then its name, how it was
/// earned and its tier. Reduce Motion: it fades in where it is.
struct EarnMomentView: View {
    let info: BadgeInfo
    /// How many more are waiting after this one.
    var more = 0
    let done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dimmed = false
    @State private var landed = false
    @State private var shown = false
    @State private var share: Image?

    var body: some View {
        ZStack {
            Color.black.opacity(dimmed ? 0.88 : 0)
                .ignoresSafeArea()
                .onTapGesture { finish() }
                .accessibilityHidden(true)
            VStack(spacing: Space.g4) {
                Spacer(minLength: Space.g6)
                Medal(spec: info.spec, size: 160)
                    .rotation3DEffect(.degrees(landed || reduceMotion ? 0 : -360), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
                    .offset(y: landed || reduceMotion ? 0 : -300)
                    .scaleEffect(landed || reduceMotion ? 1 : 0.7)
                    .opacity(landed ? 1 : 0)
                VStack(spacing: Space.g2) {
                    Caps(text: "Badge earned", color: Sprint.done)
                    Text(info.name)
                        .wide(.screen)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    if let earned = info.earned {
                        Text(earned)
                            .font(.subheadline.weight(.semibold))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(info.tierLine).tSub()
                }
                .foregroundStyle(Color.white)
                .opacity(shown ? 1 : 0)
                .accessibilityElement(children: .combine)
                Spacer(minLength: Space.g4)
                HStack(spacing: Space.g3) {
                    if let share {
                        ShareLink(item: share, preview: SharePreview(info.name, image: share)) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.sprint(.secondary, .medium))
                        .frame(maxWidth: .infinity)
                    }
                    Button(more > 0 ? "Next" : "Done") { finish() }
                        .buttonStyle(.sprint(.primary, .medium))
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("earnMomentDone")
                }
                .opacity(shown ? 1 : 0)
            }
            .padding(.horizontal, Space.g6)
            .padding(.bottom, Space.g4)
        }
        .accessibilityAddTraits(.isModal)
        .onAppear(perform: land)
    }

    private func land() {
        share = BadgeShareCard.render(info)
        withAnimation(Motion.animation(Motion.fade, reduceMotion: reduceMotion)) { dimmed = true }
        withAnimation(Motion.animation(Motion.bounce, reduceMotion: reduceMotion)) { landed = true }
        withAnimation(Motion.animation(Motion.glide, reduceMotion: reduceMotion)?.delay(0.35)) { shown = true }
        // One haptic, as the medal settles.
        Task {
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 420))
            Feel.entered()
        }
        let words: String = "Badge earned: \(info.name)"
        AccessibilityNotification.Announcement(words).post()
    }

    private func finish() {
        withAnimation(Motion.animation(Motion.fade, reduceMotion: reduceMotion)) {
            dimmed = false
            shown = false
            landed = false
        }
        Task {
            try? await Task.sleep(for: .milliseconds(200))
            done()
        }
    }
}
