import SwiftUI
import WatchKit

/// Until the phone can share eligibility and actual plans, keep demo loads
/// out of user builds. The watch timer never imports or saves workouts.
@main
struct BruutWatchApp: App {
    var body: some Scene {
        WindowGroup {
            #if DEBUG && !BRUUT_LOG_ONLY
            if ProcessInfo.processInfo.arguments.contains("-sampleWatch") {
                WatchLogger()
            } else {
                WatchTimer()
            }
            #else
            WatchTimer()
            #endif
        }
    }
}

private struct WatchTimer: View {
    @State private var start: Date?
    @State private var elapsed: TimeInterval = 0
    var body: some View {
        ScrollView {
            VStack {
                Text("Stopwatch").font(.headline)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let seconds = Int(elapsed + (start.map { max(0, context.date.timeIntervalSince($0)) } ?? 0))
                    Text(String(format: "%02d:%02d", seconds / 60, seconds % 60))
                        .font(.title.monospacedDigit())
                }
                Button(start == nil ? "Start" : "Pause") {
                    if let start {
                        elapsed += max(0, Date.now.timeIntervalSince(start))
                        self.start = nil
                    } else { start = .now }
                }
                Button("Reset") { start = nil; elapsed = 0 }
                Text("This stopwatch doesn’t save a workout.")
                    .font(.footnote)
            }
        }
    }
}

#if DEBUG && !BRUUT_LOG_ONLY
/// The board language at watch scale. The Watch target can't see the app's
/// Swift, so these mirror `DesignSystem/Sprint.swift` (`primary`, `onPrimary`,
/// `done`, `steelInk`, `muted`) and `BoardPalette.greenInk`. Change them there
/// first, then here.
/// White is the log button only. A state is a word in its colour on black,
/// never a filled screen: rest is steel ink, done is green.
nonisolated enum WatchInk {
    /// #B9C2CD: rest and waiting words.
    static let steelInk = Color(red: 0.725, green: 0.761, blue: 0.804)
    /// #F4F4F5: the one action (the log button).
    static let primary = Color(red: 0.957, green: 0.957, blue: 0.961)
    /// #0A0A0B: the glyph on the white button.
    static let onPrimary = Color(red: 0.039, green: 0.039, blue: 0.043)
    /// #2FD67B emerald: done.
    static let green = Color(red: 0.184, green: 0.839, blue: 0.482)
    /// #04220F: ink on green.
    static let greenInk = Color(red: 0.016, green: 0.133, blue: 0.059)
    /// #9A9A9A: secondary text.
    static let muted = Color(red: 0.604, green: 0.604, blue: 0.604)
    /// The ring's empty track.
    static let track = Color.white.opacity(0.10)
    /// A quiet button's fill.
    static let quiet = Color.white.opacity(0.14)
    /// The line under a state word.
    static let line = Color.white.opacity(0.78)

    /// Words: heavy, condensed, slanted (the app's `display`).
    static func word(_ size: CGFloat) -> Font {
        .system(size: size, weight: .heavy).width(.condensed).italic()
    }

    /// Numbers: heavy, compressed, upright, fixed-width (the app's `numeral`).
    static func numeral(_ size: CGFloat) -> Font {
        .system(size: size, weight: .heavy).width(.compressed).monospacedDigit()
    }
}

struct WatchLift: Identifiable {
    let id = UUID()
    let name: String
    let sets: Int
    var weight: Double
    let reps: Int
    var step: Double = 5
    var rest: Int = 150
}

@Observable
final class WatchWorkout {
    var lifts: [WatchLift] = [
        // A sample to try the controls with, not your plan or your history.
        WatchLift(name: "Bench", sets: 4, weight: 135, reps: 6),
        WatchLift(name: "Incline DB", sets: 3, weight: 40, reps: 10, rest: 120),
        WatchLift(name: "Seated OHP", sets: 4, weight: 75, reps: 8),
    ]
    var liftIndex = 0
    var set = 1
    var restEnds: Date?
    var restTotal: Double = 150
    var finished = false

    var lift: WatchLift { lifts[liftIndex] }
    var totalSets: Int { lifts.reduce(0) { $0 + $1.sets } }

    /// Success for a set. No record haptic: the sample has no history to beat.
    func log() {
        WKInterfaceDevice.current().play(.success)
        restTotal = Double(lift.rest)
        if set < lift.sets {
            set += 1
        } else if liftIndex < lifts.count - 1 {
            liftIndex += 1
            set = 1
        } else {
            finished = true
            return
        }
        restEnds = .now.addingTimeInterval(restTotal)
    }

    func skipRest() { restEnds = nil }
    func addRest() { restEnds = restEnds?.addingTimeInterval(30); restTotal += 30 }
}

struct WatchLogger: View {
    @State private var workout = WatchWorkout()

    var body: some View {
        Group {
            if workout.finished {
                DoneView(workout: workout)
            } else if let end = workout.restEnds, end > .now {
                RestRing(workout: workout, end: end)
            } else {
                SetView(workout: workout)
            }
        }
        .background(Color.black)
    }
}

// MARK: - Set

private struct SetView: View {
    @Bindable var workout: WatchWorkout

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(workout.lift.name.uppercased())
                    .font(WatchInk.word(17))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                Text("Set \(workout.set) of \(workout.lift.sets)")
                    .font(.caption2)
                    .foregroundStyle(WatchInk.muted)
                    .lineLimit(1)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(Int(workout.lifts[workout.liftIndex].weight))")
                    .font(WatchInk.numeral(40))
                    .foregroundStyle(Color.white)
                    .contentTransition(.numericText())
                Text("lb").font(.caption2).foregroundStyle(WatchInk.muted)
                Text("×").font(WatchInk.numeral(22)).foregroundStyle(WatchInk.muted)
                Text("\(workout.lift.reps)")
                    .font(WatchInk.numeral(40))
                    .foregroundStyle(Color.white)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .focusable()
            .digitalCrownRotation($workout.lifts[workout.liftIndex].weight, from: 0, through: 600,
                                  by: workout.lift.step, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(Int(workout.lift.weight)) pounds for \(workout.lift.reps) reps. Turn the crown to change the weight.")
            Text("Sample workout · not saved")
                .font(.caption2)
                .foregroundStyle(WatchInk.muted)
            Spacer(minLength: 4)
            LogButton { workout.log() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// The screen's one white fill: a full-width rounded button (r14) with a
/// black check, the watch's version of the app's inset action.
private struct LogButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            WatchCheckGlyph()
                .stroke(WatchInk.onPrimary, style: StrokeStyle(lineWidth: 3.5, lineCap: .square, lineJoin: .miter))
                .frame(width: 30, height: 30)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(WatchInk.primary))
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log set")
    }
}

// MARK: - Rest

private struct RestRing: View {
    let workout: WatchWorkout
    let end: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let left = max(0, end.timeIntervalSince(context.date))
            RestFace(workout: workout, left: left)
                // A click at 3, 2, 1, then stop: a timer you control ending.
                .onChange(of: Int(left.rounded(.up))) { _, s in
                    if (1...3).contains(s) { WKInterfaceDevice.current().play(.click) }
                }
                .onChange(of: left <= 0) { _, done in
                    if done { WKInterfaceDevice.current().play(.stop); workout.skipRest() }
                }
        }
    }
}

/// Rest on black: the word in steel ink, a steel drain ring, white numerals.
private struct RestFace: View {
    let workout: WatchWorkout
    let left: Double

    private var fraction: Double {
        guard workout.restTotal > 0 else { return 0 }
        return min(1, max(0, left / workout.restTotal))
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("REST")
                    .font(WatchInk.word(17))
                    .foregroundStyle(WatchInk.steelInk)
                Spacer(minLength: 4)
                Text("Next: \(Int(workout.lift.weight)) × \(workout.lift.reps)")
                    .font(.caption2)
                    .foregroundStyle(WatchInk.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            ZStack {
                WatchRing(progress: fraction, color: WatchInk.steelInk, lineWidth: 8)
                Text(Duration.seconds(left.rounded(.up)).formatted(.time(pattern: .minuteSecond)))
                    .font(WatchInk.numeral(34))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 12)
            }
            .frame(width: 92, height: 92)
            HStack(spacing: 6) {
                QuietWatchButton(title: "+30s") { workout.addRest() }
                QuietWatchButton(title: "Skip") { workout.skipRest() }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

/// A secondary control: white words on white at 14%, never the primary.
private struct QuietWatchButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity, minHeight: 32)
                .background(Capsule().fill(WatchInk.quiet))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Done

/// Done on black: TRAINED in green beside a closed green ring and its check.
private struct DoneView: View {
    let workout: WatchWorkout

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                Text("TRAINED")
                    .font(WatchInk.word(28))
                    .foregroundStyle(WatchInk.green)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                ZStack {
                    WatchRing(progress: 1, color: WatchInk.green, lineWidth: 4.5)
                    WatchCheckGlyph()
                        .stroke(WatchInk.green, style: StrokeStyle(lineWidth: 3, lineCap: .square, lineJoin: .miter))
                        .frame(width: 18, height: 18)
                }
                .frame(width: 40, height: 40)
                .accessibilityHidden(true)
            }
            Text("\(workout.totalSets) sets · \(workout.lifts.count) lifts")
                .font(.footnote)
                .foregroundStyle(WatchInk.line)
            Text("Sample workout · not saved. Logging from the watch is on the way.")
                .font(.caption2)
                .foregroundStyle(WatchInk.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: - Marks

/// The app's ring at watch scale: flat, square ends, from 12 o'clock
/// clockwise, on a white-10% track. No round caps, gradient or glow.
private struct WatchRing: View {
    let progress: Double
    let color: Color
    let lineWidth: CGFloat

    var body: some View {
        let fraction = min(1, max(0, progress.isFinite ? progress : 0))
        ZStack {
            Circle()
                .stroke(WatchInk.track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                .rotationEffect(.degrees(-90))
        }
        .padding(lineWidth / 2)
    }
}

/// The ring's check, copied from the app's `CheckGlyph` (the Watch can't
/// import it).
nonisolated struct WatchCheckGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let k = min(rect.width, rect.height) / 24
        let ox = rect.midX - 12 * k, oy = rect.midY - 12 * k
        var p = Path()
        p.move(to: CGPoint(x: ox + 5 * k, y: oy + 12.5 * k))
        p.addLine(to: CGPoint(x: ox + 9.5 * k, y: oy + 17 * k))
        p.addLine(to: CGPoint(x: ox + 19 * k, y: oy + 7.5 * k))
        return p
    }
}
#endif
