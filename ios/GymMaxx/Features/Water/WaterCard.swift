import SwiftUI
import UIKit

// MARK: - Haptics and the goal moment

/// Water's haptics, behind the same Haptics switch as the rest of the app
/// (Settings, Sounds and haptics) and silent under UI tests. A light tap
/// for each drink, a soft one when one goes, success once for the goal.
enum WaterFeel {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let notify = UINotificationFeedbackGenerator()

    private static var on: Bool { Feel.hapticsOn && !Motion.uiTesting }

    static func added() {
        guard on else { return }
        light.impactOccurred(intensity: 0.7)
        light.prepare()
    }

    static func removed() {
        guard on else { return }
        soft.impactOccurred(intensity: 0.5)
        soft.prepare()
    }

    static func goal() {
        guard on else { return }
        notify.notificationOccurred(.success)
        notify.prepare()
    }
}

/// Every screen logs water through `perform`, so each change gets one
/// haptic whichever screen made it, and reaching the goal is marked once a
/// day: one success haptic and one bump of `celebrations`, which every
/// bottle takes as its `celebrate`.
@Observable
final class WaterMoments {
    static let shared = WaterMoments()

    /// Goes up by one the first time each day a change takes today's
    /// total to the goal.
    private(set) var celebrations = 0

    /// The start of the day already celebrated, kept across launches so a
    /// relaunch, or an undo and a re-add, doesn't celebrate twice.
    @ObservationIgnored private var celebratedDay: Date?
    private static let dayKey = "waterGoalCelebratedDay"

    /// Runs a change to the water log (an add, edit, removal or undo),
    /// then plays its haptic, or the goal moment when this change reached
    /// the goal for the first time today. Nothing plays when nothing changed.
    @discardableResult
    func perform<T>(_ change: () -> T) -> T {
        let store = WaterStore.shared
        let before = store.changeCount
        let wasReached = store.reachedGoal
        let result = change()
        guard store.changeCount != before, let last = store.lastChange else { return result }
        if !wasReached, store.reachedGoal, claimToday(store) {
            celebrations += 1
            WaterFeel.goal()
        } else if last.deltaMilliliters > 0 {
            WaterFeel.added()
        } else {
            WaterFeel.removed()
        }
        return result
    }

    /// True once per day.
    private func claimToday(_ store: WaterStore) -> Bool {
        let day = store.today
        if celebratedDay == day { return false }
        if !store.isDemo {
            if let saved = UserDefaults.standard.object(forKey: Self.dayKey) as? Date, saved == day {
                celebratedDay = day
                return false
            }
            UserDefaults.standard.set(day, forKey: Self.dayKey)
        }
        celebratedDay = day
        return true
    }
}

/// The inline Undo after a drink is logged: a small capsule, never a toast
/// over the screen. It sits in a slot that keeps its height, so nothing
/// moves when it comes and goes.
struct WaterUndoButton: View {
    /// What VoiceOver reads, like "Undo 12 ounces".
    let spoken: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.g1) {
                Image(systemName: "arrow.uturn.backward")
                    .font(.caption.weight(.bold))
                Text("Undo")
                    .font(.footnote.weight(.semibold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, Space.g3)
            .frame(minHeight: 30)
            .background(Sprint.s2, in: .capsule)
            .hitSlop44()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spoken)
        .accessibilityIdentifier("undoWater")
    }
}

// MARK: - Home card

/// Water on Home, as the half tile beside Steps: the small bottle at the
/// trailing edge, today against the goal, and the quick add under your
/// thumb. About 172 pt tall: the bottle's 96 pt, the 44 pt buttons and the
/// tile's padding. Steps beside it stretches to match.
///
/// The card is the bottle's container: past the goal the overflow floods
/// it from the bottom up, behind the text, the bottle and the buttons
/// (`WaterSceneView`), a quarter full at 150%, half at 200%, to the top
/// from 300%, leaning and swishing as the phone tilts. Labels that would
/// be grey turn near-white once the card floods, so they read on the water.
///
/// The quick add logs at once, with a light haptic, and shows Undo in the
/// status line for 5 s; − beside it takes the same glass off today (newest
/// drinks first, never below zero) with the same Undo. The bottle, the
/// numbers and ••• open the tracker.
struct WaterCard: View {
    var open: () -> Void

    @State private var water = WaterStore.shared
    @State private var moments = WaterMoments.shared
    @State private var undoShown = false
    /// Goes up with each quick add, restarting Undo's 5 s.
    @State private var undoToken = 0
    @State private var lastAdded: Double = 0
    /// The last quick change took water off (Undo puts it back).
    @State private var lastWasRemoval = false
    /// Where the bottle stands in the card, for the scene behind.
    @State private var bottleFrame: CGRect = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.zoomNamespace) private var zoom

    private static let bottleHeight: CGFloat = 96

    private var undoVisible: Bool { undoShown && water.canUndoLast }

    /// Past the goal the card holds water.
    private var flooded: Bool { water.progress > 1.0005 }

    /// Secondary text: grey on the dry card, near-white on the water.
    private var ink: Color { flooded ? Color.white.opacity(0.82) : BruutColor.grey1 }

    private var fade: Animation? {
        if Motion.uiTesting { return nil }
        return Motion.animation(Motion.settle, reduceMotion: reduceMotion)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        VStack(alignment: .leading, spacing: Space.g2) {
            HStack(alignment: .top, spacing: Space.g2) {
                VStack(alignment: .leading, spacing: 2) {
                    Button(action: open) { heading.contentShape(.rect) }
                        .pressFeel()
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Water today")
                        .accessibilityValue(water.accessibilitySummary)
                        .accessibilityHint("Opens the water tracker")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityIdentifier("waterSummary")
                    Spacer(minLength: Space.g1)
                    statusSlot
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                Button(action: open) {
                    // The bottle itself is drawn by the scene behind.
                    Color.clear
                        .frame(width: Self.bottleHeight * WaterBottleGeometry.aspect, height: Self.bottleHeight)
                        .contentShape(.rect)
                        .onGeometryChange(for: CGRect.self) { proxy in
                            proxy.frame(in: .named("waterCardScene"))
                        } action: { rect in
                            bottleFrame = rect
                        }
                }
                .pressFeel()
                // The summary button already says all this and opens the same screen.
                .accessibilityHidden(true)
            }
            .frame(minHeight: Self.bottleHeight, alignment: .top)

            actions
        }
        .padding(.vertical, Space.g3)
        .padding(.leading, 11)
        .padding(.trailing, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            ZStack {
                Sprint.s1
                WaterSceneView(fill: water.progress, style: .compact,
                               disturbance: water.changeCount,
                               celebrate: moments.celebrations,
                               tiltEnabled: true,
                               bottle: bottleFrame)
            }
            .clipShape(shape)
        }
        .overlay { shape.strokeBorder(Color.white.opacity(0.05), lineWidth: 1) }
        .coordinateSpace(.named("waterCardScene"))
        .zoomSource(ZoomID.water, in: zoom, cornerRadius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("waterCard")
        .task(id: undoToken) {
            guard undoToken > 0 else { return }
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            withAnimation(fade) { undoShown = false }
        }
    }

    // MARK: Pieces

    private var heading: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Image(systemName: "drop.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Sprint.info)
                    .frame(width: 14, height: 14)
                Caps(text: "Water", color: ink)
            }
            // "64 / 100 OZ" on one line when it fits, the goal under the
            // number when it doesn't (ml totals, big text).
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    total
                    goal
                }
                VStack(alignment: .leading, spacing: 0) {
                    total
                    goal
                }
            }
            .padding(.top, 2)
        }
    }

    private var total: some View {
        Text(water.todayText)
            .font(.numeral(30, .black))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .contentTransition(.numericText(value: water.todayMilliliters))
            .animation(fade, value: water.todayMilliliters)
    }

    private var goal: some View {
        Text(water.hasGoal ? "/ " + water.goalText : water.unit.label)
            .font(.numeral(16))
            .textCase(.uppercase)
            .foregroundStyle(ink)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    /// The remaining line, GOAL REACHED in green with the closed ring at
    /// the goal, or Undo in its place for 5 s after a quick add.
    private var statusSlot: some View {
        ZStack(alignment: .leading) {
            status
                .opacity(undoVisible ? 0 : 1)
                .accessibilityHidden(undoVisible)
            if undoVisible {
                WaterUndoButton(spoken: lastWasRemoval
                                ? "Undo removing \(water.unit.spoken(lastAdded))"
                                : "Undo \(water.unit.spoken(lastAdded))") { undo() }
                    .transition(.opacity)
            }
        }
    }

    /// What's left, or the goal met: the word in green caps (two lines
    /// when the half tile needs it) and the 32 pt closed ring beside it.
    /// The bottle stays the gauge, so there's no ring before the goal.
    @ViewBuilder private var status: some View {
        if water.reachedGoal {
            HStack(alignment: .center, spacing: 6) {
                Text("Goal reached")
                    .font(.displaySection)
                    .textCase(.uppercase)
                    .foregroundStyle(Sprint.done)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .fixedSize(horizontal: false, vertical: true)
                MarkView(mark: .ring(progress: 1), size: .row)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Goal reached, \(water.percentText)")
        } else {
            Text(water.hasGoal ? "\(water.remainingText) remaining" : "Logged today")
                .font(.caption.weight(.medium))
                .foregroundStyle(BruutColor.grey1)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }

    /// The quick add (white, the one primary action), − for the same glass
    /// off, and ••• for the tracker: three 44 pt targets that fit the half
    /// tile, the add taking what the other two leave.
    private var actions: some View {
        HStack(spacing: 6) {
            Button(action: quickAdd) {
                Text(water.quickAddText.uppercased())
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(Sprint.onPrimary)
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, minHeight: Space.minHit)
                    .background(Sprint.primary, in: .capsule)
                    .contentShape(.rect)
            }
            .pressFeel()
            .accessibilityLabel("Add \(water.unit.spoken(water.quickAddMilliliters, style: .preset)) of water")
            .accessibilityIdentifier("addWater")

            Button(action: quickRemove) {
                Image(systemName: "minus")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: Space.minHit, height: Space.minHit)
                    .background(Sprint.s2, in: .rect(cornerRadius: Radius.control, style: .continuous))
                    .contentShape(.rect)
            }
            .pressFeel()
            .disabled(!water.canRemove)
            .opacity(water.canRemove ? 1 : 0.4)
            .accessibilityLabel("Remove \(water.unit.spoken(water.quickAddMilliliters, style: .preset)) of water")
            .accessibilityHint("Takes it off today’s newest drinks")
            .accessibilityIdentifier("removeWater")

            Button(action: open) {
                Image(systemName: "ellipsis")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: Space.minHit, height: Space.minHit)
                    .background(Sprint.s2, in: .rect(cornerRadius: Radius.control, style: .continuous))
                    .contentShape(.rect)
            }
            .pressFeel()
            .accessibilityLabel("More")
            .accessibilityHint("Opens the water tracker")
            .accessibilityIdentifier("openWater")
        }
    }

    // MARK: Actions

    /// Saves at once, every tap its own entry: nothing waits on the bottle.
    private func quickAdd() {
        let added: WaterEntry? = moments.perform({ water.addQuick() })
        guard let entry = added else { return }
        lastAdded = entry.milliliters
        lastWasRemoval = false
        withAnimation(fade) { undoShown = true }
        undoToken += 1
    }

    /// Takes the usual glass off today, with the same Undo.
    private func quickRemove() {
        let removed: Double = moments.perform({ water.removeQuick() })
        guard removed > 0 else { return }
        lastAdded = removed
        lastWasRemoval = true
        withAnimation(fade) { undoShown = true }
        undoToken += 1
    }

    private func undo() {
        _ = moments.perform { water.undo() }
        withAnimation(fade) { undoShown = false }
    }
}
