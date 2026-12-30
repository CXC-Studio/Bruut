import SwiftUI

// Home's day cards side by side (build 32): seven days, seven cards, every
// day a stop. The cards follow the finger, the two in view share one height
// that slides from one's own to the other's, and the page under them rides
// along. What decides all that is here, apart from the drawing, so the rules
// can be tested.

// MARK: - The rules

nonisolated enum HomePagerRules {
    /// The week's days, Monday to Sunday.
    static let days = 0...6
    /// Between two cards. What is left of the page's margin shows the next
    /// card's edge: 12 of it, 8 on the small iPhone.
    static let gap: CGFloat = 8

    static func peek(gutter: CGFloat) -> CGFloat { gutter - gap }

    /// How the card changes day.
    enum Mode: Equatable, Sendable {
        /// The cards follow the finger.
        case pages
        /// Reduce Motion: one card, its neighbours' edges beside it. A swipe
        /// changes the day when it ends (`HomeDaySwipe`), with a fade.
        case still
        /// A workout is under way: one card and no swipe. The week's tiles
        /// still show another day.
        case locked
    }

    static func mode(active: Bool, reduceMotion: Bool) -> Mode {
        if active { return .locked }
        return reduceMotion ? .still : .pages
    }

    // MARK: Where the pager is

    /// Which card is in the middle, from the scroll view's readings: 3 is
    /// Thursday's, 3.5 half way from it to Friday's. Counted from one end of
    /// the scroll to the other, so it holds however the margins are reported.
    /// Nil before the cards are laid out.
    static func position(offset: CGFloat, leading: CGFloat, trailing: CGFloat, content: CGFloat, container: CGFloat) -> CGFloat? {
        let first = -leading, last = content + trailing - container
        guard last - first > 1 else { return nil }
        return (offset - first) / (last - first) * CGFloat(days.upperBound)
    }

    /// The two days in view and how far the pager is from one to the other.
    struct Turn: Equatable, Sendable {
        let from: Int
        let to: Int
        /// 0 with `from` in the middle, up to 1.
        let t: CGFloat

        /// A card is in the middle and nothing is moving.
        var rests: Bool { t == 0 }
    }

    /// Past an end of the week the end's own card holds.
    static func turn(at position: CGFloat) -> Turn {
        let p = min(CGFloat(days.upperBound), max(CGFloat(days.lowerBound), position))
        let near = Int(p.rounded())
        if abs(p - CGFloat(near)) < 0.001 { return Turn(from: near, to: near, t: 0) }
        let from = Int(p.rounded(.down))
        return Turn(from: from, to: from + 1, t: p - CGFloat(from))
    }

    /// The day a scroll that stopped at `position` is on.
    static func landing(_ position: CGFloat) -> Int {
        min(days.upperBound, max(days.lowerBound, Int(position.rounded())))
    }

    // MARK: Height and colour

    /// The one height both cards in view have: from the one's own to the
    /// other's in step with the finger. Nil until both are known.
    static func height(_ turn: Turn, _ heights: [CGFloat?]) -> CGFloat? {
        guard heights.indices.contains(turn.from), heights.indices.contains(turn.to),
              let a = heights[turn.from], let b = heights[turn.to] else { return nil }
        return a + (b - a) * turn.t
    }

    /// How far a day's card is from the middle, 0 to 1: how much of a
    /// neighbour's lighter grey it wears.
    static func away(_ day: Int, position: CGFloat) -> CGFloat {
        min(1, abs(CGFloat(day) - position))
    }

    // MARK: Changing the day

    /// Where a swipe that would come to rest `target` points along ends: on
    /// the card it began on or the one beside it, never further.
    static func stop(from start: CGFloat, target: CGFloat, page: CGFloat) -> CGFloat {
        guard page > 0 else { return target }
        return start + min(1, max(-1, ((target - start) / page).rounded())) * page
    }

    /// VoiceOver's flick on the title: one day on or back; nil at the week's
    /// ends.
    static func adjusted(_ day: Int, on: Bool) -> Int? {
        let next = on ? day + 1 : day - 1
        return days.contains(next) ? next : nil
    }

    /// The day on the card. A day chosen on another date than now is a day of
    /// another week, so today shows.
    static func shown(picked: Int?, on chosen: Date, now: Date, today: Int, calendar: Calendar) -> Int {
        guard let picked, !isNewDay(chosen, now, calendar) else { return today }
        return min(days.upperBound, max(days.lowerBound, picked))
    }

    static func isNewDay(_ then: Date, _ now: Date, _ calendar: Calendar) -> Bool {
        !calendar.isDate(then, inSameDayAs: now)
    }

    /// Whether a press on the card counts: not while a finger is swiping the
    /// cards, nor in the moment it lets go.
    static func pressCounts(swiping: Bool, since end: Date?, now: Date) -> Bool {
        guard !swiping else { return false }
        return end.map { abs(now.timeIntervalSince($0)) > 0.1 } ?? true
    }
}

/// A swipe across Home's card under Reduce Motion, where nothing follows the
/// finger: to the left shows the day after the one on the card, to the right
/// the day before, within the week the strip shows. Which day, worked out
/// apart from the gesture so the rule can be tested.
nonisolated enum HomeDaySwipe {
    /// How far a finger travels before the drag counts at all.
    static let reach: CGFloat = 24
    /// How far sideways a swipe has to end to turn the day.
    static let turn: CGFloat = 48

    /// The day a drag ending `across` points sideways and `down` points
    /// along the page turns to; nil for a drag that is short, more along the
    /// page than across it (a scroll), or off the end of the week.
    static func day(from shown: Int, across: CGFloat, down: CGFloat) -> Int? {
        guard abs(across) >= turn, sideways(across: across, down: down) else { return nil }
        return HomePagerRules.adjusted(shown, on: across < 0)
    }

    /// More across the page than along it.
    static func sideways(across: CGFloat, down: CGFloat) -> Bool { abs(across) > 2 * abs(down) }
}

/// What VoiceOver says when the title turns to another day.
enum HomePagerWords {
    /// "Friday 11, planned, Pull, 6 lifts". A day whose name says no more
    /// than its tile ("Not logged", "Rest") isn't named twice.
    static func turned(to day: HomeRowDay, _ card: HomeCardModel) -> String {
        var parts = [day.spoken]
        let name = card.homeTitle ?? card.title
        if !day.spoken.lowercased().contains(name.lowercased()) { parts.append(name) }
        let own = card.lifts.filter { !$0.quiet }.count
        if own > 0 { parts.append("\(own) \(own == 1 ? "lift" : "lifts")") }
        return parts.joined(separator: ", ")
    }

    static func end(last: Bool) -> String { last ? "Last day of the week" : "First day of the week" }
}

// MARK: - The pager's state

/// Where the pager is and how tall its cards are. The finger's place is kept
/// here and never in Home's own state: Home's body reads the log and the
/// program each time it runs, so only the pager and the few small views that
/// move with it may read `position`.
@Observable
final class HomePager {
    /// The card the scroll view is on or going to (`scrollPosition(id:)`). It
    /// changes half way through a swipe; `target` doesn't.
    var at: Int?
    /// Which card is in the middle, in cards (`HomePagerRules.position`).
    private(set) var position: CGFloat
    /// Each day's title and lifts, and its key, as tall as they want to be.
    private(set) var uppers: [CGFloat?] = Array(repeating: nil, count: HomePagerRules.days.count)
    private(set) var feet: [CGFloat?] = Array(repeating: nil, count: HomePagerRules.days.count)
    /// The day VoiceOver turned to, until its title has taken the focus.
    var spoken: Int?

    /// The day the pager rests on, or was last sent to.
    @ObservationIgnored private(set) var target: Int
    /// A finger moves the cards, or did and they are coming to rest: the
    /// scroll view's readings count. A tap on a tile slides them with
    /// SwiftUI's own animation, straight from one day's height to the other's.
    @ObservationIgnored private(set) var byHand = false
    /// The scroll view's last reading, whoever moved it.
    @ObservationIgnored private var seen: CGFloat?
    @ObservationIgnored private var swiping = false
    @ObservationIgnored private var swiped: Date?

    init(day: Int) {
        at = day
        position = CGFloat(day)
        target = day
    }

    // MARK: Moving

    /// Shows a day in one move, however far: call it in the animation it
    /// should slide on.
    func turn(to day: Int) {
        byHand = false
        swiping = false
        target = day
        at = day
        position = CGFloat(day)
        seen = nil
    }

    func rests(on day: Int) -> Bool { target == day && position == CGFloat(day) }

    /// The scroll view moved.
    func moved(to place: CGFloat?) {
        seen = place
        guard byHand, let place, abs(place - position) > 0.0005 else { return }
        position = place
    }

    /// A finger began to swipe, or let go. `cards` is false where nothing
    /// follows it (`HomeStillCard`).
    func swipe(_ on: Bool, cards: Bool = true, now: Date = .now) {
        if swiping, !on { swiped = now }
        swiping = on
        if on, cards { byHand = true }
    }

    /// The cards came to rest. The day in the middle after a swipe, or after
    /// VoiceOver scrolled them; nil after a move the page made itself.
    func rested() -> Int? {
        swipe(false)
        if !byHand {
            guard let seen, HomePagerRules.turn(at: seen).rests, HomePagerRules.landing(seen) != target else { return nil }
            position = seen
        }
        byHand = false
        target = HomePagerRules.landing(position)
        position = CGFloat(target)
        return target
    }

    /// It stopped between two cards, which the scroll view should never do.
    var isOff: Bool { byHand && abs(position - CGFloat(HomePagerRules.landing(position))) > 0.02 }

    func takesPress(now: Date = .now) -> Bool {
        HomePagerRules.pressCounts(swiping: swiping, since: swiped, now: now)
    }

    // MARK: Heights

    func measured(_ day: Int, upper: CGFloat) {
        if uppers.indices.contains(day), uppers[day] != upper { uppers[day] = upper }
    }

    func measured(_ day: Int, foot: CGFloat) {
        if feet.indices.contains(day), feet[day] != foot { feet[day] = foot }
    }

    /// Each card's own height inside its padding.
    private var heights: [CGFloat?] {
        zip(uppers, feet).map { upper, foot in upper.flatMap { u in foot.map { u + $0 } } }
    }

    /// The height a day's card takes, inside its padding; nil for its own.
    /// The card at rest in the middle always has its own, so what stands
    /// under it needs no measuring first; the others stand level with it.
    func height(of day: Int) -> CGFloat? {
        let turn = HomePagerRules.turn(at: position)
        if turn.rests, turn.from == day { return nil }
        return HomePagerRules.height(turn, heights) ?? (turn.rests ? 0 : nil)
    }

    /// What a swipe under way does to the page under the cards; nil at rest.
    var fold: NavFoldTurn? {
        let turn = HomePagerRules.turn(at: position)
        let heights = self.heights
        guard !turn.rests, let now = HomePagerRules.height(turn, heights),
              let a = heights[turn.from], let b = heights[turn.to] else { return nil }
        return NavFoldTurn(from: a - now, to: b - now, t: turn.t)
    }
}

// MARK: - The cards side by side

/// One swipe, one card. The system's `alwaysByOne` isn't documented to hold
/// where a card is narrower than the scroll view, so the page is picked here
/// and the system's own alignment then seats it exactly.
nonisolated struct HomePageStep: ScrollTargetBehavior {
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let count = CGFloat(HomePagerRules.days.count)
        let page = (context.contentSize.width + HomePagerRules.gap) / count
        target.rect.origin.x = HomePagerRules.stop(from: context.originalTarget.rect.origin.x,
                                                   target: target.rect.origin.x, page: page)
        ViewAlignedScrollTargetBehavior(limitBehavior: .never).updateTarget(&target, context: context)
    }
}

/// Home's seven cards. `day` is the one that counts: the last the pager
/// settled on, or a tile was tapped for.
struct HomeCardPager<Card: View>: View {
    let pager: HomePager
    let day: Int
    let gutter: CGFloat
    /// A swipe came to rest on this day.
    let landed: (Int) -> Void
    @ViewBuilder let card: (Int) -> Card

    var body: some View {
        HomePagerScroll(pager: pager, day: day, gutter: gutter, landed: landed, cards:
            HStack(alignment: .top, spacing: HomePagerRules.gap) {
                ForEach(Array(HomePagerRules.days), id: \.self) { i in
                    card(i)
                        .containerRelativeFrame(.horizontal)
                        // The cards beside it are only edges: nothing of
                        // them is read out or found by a test.
                        .accessibilityHidden(i != day)
                }
            }
            .scrollTargetLayout()
        )
    }
}

/// The scroll view, apart from the cards it was given: its place changes half
/// way through a swipe, and that must not draw seven cards again.
private struct HomePagerScroll<Cards: View>: View {
    @Bindable var pager: HomePager
    let day: Int
    let gutter: CGFloat
    let landed: (Int) -> Void
    let cards: Cards

    var body: some View {
        // Read here, so the scroll view follows it.
        let _ = pager.at
        ScrollViewReader { proxy in
            ScrollView(.horizontal) { cards }
                .scrollIndicators(.hidden)
                .contentMargins(.horizontal, gutter, for: .scrollContent)
                // The page's own margin (pull to refresh) passes down.
                .contentMargins(.vertical, 0, for: .scrollContent)
                .defaultScrollAnchor(nil)
                .scrollTargetBehavior(HomePageStep())
                .scrollPosition(id: $pager.at, anchor: .center)
                .onScrollGeometryChange(for: CGFloat?.self) { (geo: ScrollGeometry) -> CGFloat? in
                    HomePagerRules.position(offset: geo.contentOffset.x, leading: geo.contentInsets.leading,
                                            trailing: geo.contentInsets.trailing, content: geo.contentSize.width,
                                            container: geo.containerSize.width)
                } action: { (_: CGFloat?, place: CGFloat?) in
                    pager.moved(to: place)
                }
                .onScrollPhaseChange { (_: ScrollPhase, phase: ScrollPhase) in
                    switch phase {
                    case .interacting: pager.swipe(true)
                    case .idle:
                        let off = pager.isOff
                        guard let on = pager.rested() else { return }
                        landed(on)
                        if off { Motion.perform(Motion.travel, reduceMotion: false) { proxy.scrollTo(on, anchor: .center) } }
                    default: pager.swipe(false)
                    }
                }
                .onAppear {
                    // Belt and braces, as the dumbbell rack: open on the day.
                    proxy.scrollTo(pager.target, anchor: .center)
                }
                // The small iPhone's margin is known a pass after the first.
                .onChange(of: gutter) { _, _ in proxy.scrollTo(pager.target, anchor: .center) }
        }
        // Home went to another day itself (back to today): the cards are
        // simply there.
        .onChange(of: day, initial: true) { _, day in
            guard pager.target != day else { return }
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { pager.turn(to: day) }
        }
        .onDisappear { pager.swipe(false) }
    }
}

/// On the pager's part of the page: the parts under it move with a swipe.
struct HomePagerFold: ViewModifier {
    let pager: HomePager

    func body(content: Content) -> some View {
        content.layoutValue(key: NavFoldTurnKey.self, value: pager.fold)
    }
}

// MARK: - One card

/// Home's one card where nothing follows the finger: under Reduce Motion,
/// with its neighbours' edges and the swipe, and while a workout is under
/// way, with neither.
struct HomeStillCard<Card: View>: View {
    let pager: HomePager
    let day: Int
    let gutter: CGFloat
    /// The edges, and the swipe.
    let swipes: Bool
    let turned: (Int) -> Void
    @ViewBuilder let card: Card
    @GestureState private var sideways = false

    var body: some View {
        card
            .background {
                if swipes { edges }
            }
            .padding(.horizontal, gutter)
            // Beside the page's own scroll: only a drag that ends mostly
            // sideways counts.
            .simultaneousGesture(
                DragGesture(minimumDistance: HomeDaySwipe.reach)
                    .updating($sideways) { drag, on, _ in
                        on = HomeDaySwipe.sideways(across: drag.translation.width, down: drag.translation.height)
                    }
                    .onEnded { drag in
                        guard let next = HomeDaySwipe.day(from: day, across: drag.translation.width,
                                                          down: drag.translation.height) else { return }
                        turned(next)
                    },
                isEnabled: swipes
            )
            // A gesture beside a button doesn't cancel its press, so the card
            // takes none while it is swiped (`HomePager.takesPress`).
            .onChange(of: sideways) { _, on in pager.swipe(on, cards: false) }
            .onDisappear { pager.swipe(false) }
    }

    private var edges: some View {
        GeometryReader { g in
            ForEach([-1, 1], id: \.self) { side in
                if HomePagerRules.days.contains(day + side) {
                    HomeNeighbourFace()
                        .offset(x: CGFloat(side) * (g.size.width + HomePagerRules.gap))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - A card's ground and height

/// A card beside the middle one: a step lighter, so it reads as a card on
/// the grey page, with no words on it.
struct HomeNeighbourFace: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: BruutRadius.hero, style: .continuous)
        shape.fill(BruutColor.heroKey)
            .overlay { shape.strokeBorder(BruutColor.peekEdge, lineWidth: 1) }
    }
}

/// The hero under a day's card. In the pager it wears the neighbours' grey by
/// as much as the card is off the middle.
struct HomeCardGround: View {
    let day: Int
    var pager: HomePager? = nil

    var body: some View {
        Color.clear
            .bruutHero(fill: BruutColor.homeCard)
            .overlay {
                if let pager {
                    HomeNeighbourFace().opacity(Double(HomePagerRules.away(day, position: pager.position)))
                }
            }
            .allowsHitTesting(false)
    }
}

/// What is on a card at the height the pager gives it: the title and the
/// lifts from the top, cut where the key begins, and the key at the card's
/// foot. With no pager, or at rest in the middle, everything has its own
/// height and nothing is cut.
struct HomeCardFit<Upper: View, Foot: View>: View {
    let day: Int
    let pager: HomePager?
    /// The card's padding: how far a press or a letter may run past the edge.
    let pad: CGFloat
    /// The space over the key; the lifts may use half of it while a swipe
    /// covers them.
    let gap: CGFloat
    let upper: Upper
    let foot: Foot

    var body: some View {
        let height = pager?.height(of: day)
        HomeCardColumn(height: height) {
            HomeCardTop {
                upper
                    .onGeometryChange(for: CGFloat.self) { proxy in proxy.size.height } action: { pager?.measured(day, upper: $0) }
            }
            .clipShape(HomeCardClip(room: pad, foot: height == nil ? pad : gap / 2))
            // Always there, with or without a key in it.
            VStack(spacing: 0) { foot }
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self) { proxy in proxy.size.height } action: { pager?.measured(day, foot: $0) }
        }
    }
}

/// Two parts: the first from the top, the second at the foot. `height` nil
/// is both parts' own.
nonisolated struct HomeCardColumn: Layout {
    var height: CGFloat?

    private func own(_ view: LayoutSubview, _ width: CGFloat?) -> CGSize {
        view.sizeThatFits(ProposedViewSize(width: width, height: nil))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { own($0, proposal.width) }
        let tall = height ?? sizes.map(\.height).reduce(0, +)
        return CGSize(width: proposal.width ?? sizes.map(\.width).max() ?? 0, height: tall)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let top = subviews.first else { return }
        let foot = subviews.count > 1 ? own(subviews[1], bounds.width).height : 0
        top.place(at: CGPoint(x: bounds.minX, y: bounds.minY), anchor: .topLeading,
                  proposal: ProposedViewSize(width: bounds.width, height: max(0, bounds.height - foot)))
        if subviews.count > 1 {
            subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.maxY - foot), anchor: .topLeading,
                              proposal: ProposedViewSize(width: bounds.width, height: foot))
        }
    }
}

/// Its content at its own height, from the top of whatever height it gets.
nonisolated struct HomeCardTop: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let own = subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) ?? .zero
        return CGSize(width: own.width, height: proposal.height ?? own.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.minX, y: bounds.minY), anchor: .topLeading,
                              proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}

/// Cuts at the foot alone: `room` past the other edges, `foot` past that one.
nonisolated struct HomeCardClip: Shape {
    var room: CGFloat
    var foot: CGFloat

    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX - room, y: rect.minY - room, width: rect.width + 2 * room,
                    height: max(0, rect.height + room + foot)))
    }
}

// MARK: - VoiceOver

/// The card's title turns the day: a flick up or down shows the next or the
/// one before, and the focus goes with it to that day's title.
struct HomeTitleTurn: ViewModifier {
    let day: Int
    let pager: HomePager?
    /// Nil where a swipe is locked.
    let turn: ((Bool) -> Void)?
    #if os(iOS)
    @AccessibilityFocusState(for: .voiceOver) private var focused: Bool
    #endif

    func body(content: Content) -> some View {
        if let turn, let pager {
            content
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: turn(true)
                    case .decrement: turn(false)
                    @unknown default: break
                    }
                }
                #if os(iOS)
                .accessibilityFocused($focused)
                .onChange(of: pager.spoken, initial: true) { _, asked in
                    guard asked == day else { return }
                    focused = true
                    pager.spoken = nil
                }
                #endif
        } else {
            content
        }
    }
}
