import SwiftUI
import WatchKit

/// The wrist logger. Turn the crown for the weight, tap the big check to log
/// the set, and the rest ring counts down to the next one. It runs today's
/// workout on its own for now; syncing with the phone comes with WatchConnectivity.
@main
struct BruutWatchApp: App {
    var body: some Scene {
        WindowGroup { WatchLogger() }
    }
}

private let coral = Color(red: 1.0, green: 0.42, blue: 0.29)
private let muted = Color(white: 0.6)

private func display(_ size: CGFloat) -> Font {
    .system(size: size, weight: .heavy).width(.condensed).italic()
}

struct WatchLift: Identifiable {
    let id = UUID()
    let name: String
    let sets: Int
    var weight: Double
    let reps: Int
    let last: String
    var step: Double = 5
    var rest: Int = 150
    /// Heaviest set so far; beating it plays the record haptic.
    var best: Double = .infinity
}

@Observable
final class WatchWorkout {
    var lifts: [WatchLift] = [
        WatchLift(name: "Bench", sets: 4, weight: 230, reps: 6, last: "225 × 6", best: 245),
        WatchLift(name: "Incline DB", sets: 3, weight: 80, reps: 10, last: "75 × 10", rest: 120, best: 85),
        WatchLift(name: "Seated OHP", sets: 4, weight: 140, reps: 8, last: "135 × 8", best: 155),
    ]
    var liftIndex = 0
    var set = 1
    var restEnds: Date?
    var restTotal: Double = 150
    var finished = false

    var lift: WatchLift { lifts[liftIndex] }

    /// Exact Watch haptics from the spec: directionUp for a record,
    /// success for a set, success again when the workout is done.
    func log() {
        let device = WKInterfaceDevice.current()
        if lift.weight > lift.best {
            device.play(.directionUp)
            lifts[liftIndex].best = lift.weight
        } else {
            device.play(.success)
        }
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
        if workout.finished {
            VStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 40)).foregroundStyle(coral)
                Text("PUSH DAY DONE").font(display(20))
                Text("Saved to Health").font(.footnote).foregroundStyle(muted)
            }
        } else if let end = workout.restEnds, end > .now {
            RestRing(workout: workout, end: end)
        } else {
            SetView(workout: workout)
        }
    }
}

private struct SetView: View {
    @Bindable var workout: WatchWorkout

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text(workout.lift.name).font(.footnote.weight(.semibold)).foregroundStyle(coral)
                Spacer()
            }
            Text("Set \(workout.set) of \(workout.lift.sets)").font(.caption2).foregroundStyle(muted)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(Int(workout.lifts[workout.liftIndex].weight))")
                    .font(display(40)).monospacedDigit()
                    .foregroundStyle(coral)
                    .contentTransition(.numericText())
                Text("lb").font(.caption2).foregroundStyle(muted)
                Text("×").font(display(22)).foregroundStyle(muted)
                Text("\(workout.lift.reps)").font(display(40)).monospacedDigit()
            }
            .focusable()
            .digitalCrownRotation($workout.lifts[workout.liftIndex].weight, from: 0, through: 600,
                                  by: workout.lift.step, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(Int(workout.lift.weight)) pounds for \(workout.lift.reps) reps. Turn the crown to change the weight.")
            Text("Last time \(workout.lift.last)").font(.caption2).foregroundStyle(muted)
            Button { workout.log() } label: {
                Image(systemName: "checkmark").font(.system(size: 26, weight: .black))
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent)
            .tint(coral)
            .foregroundStyle(.black)
            .accessibilityLabel("Log set")
        }
    }
}

private struct RestRing: View {
    let workout: WatchWorkout
    let end: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let left = max(0, end.timeIntervalSince(context.date))
            VStack(spacing: 6) {
                HStack {
                    Text("Rest").font(.footnote.weight(.semibold)).foregroundStyle(coral)
                    Spacer()
                }
                ZStack {
                    Circle().stroke(Color(white: 0.16), lineWidth: 9)
                    Circle()
                        .trim(from: 0, to: workout.restTotal > 0 ? left / workout.restTotal : 0)
                        .stroke(coral, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text(Duration.seconds(left.rounded(.up)).formatted(.time(pattern: .minuteSecond)))
                        .font(display(30)).monospacedDigit()
                }
                .frame(width: 104, height: 104)
                Text("Next: \(Int(workout.lift.weight)) × \(workout.lift.reps)").font(.caption2).foregroundStyle(muted)
                HStack {
                    Button("+30s") { workout.addRest() }
                    Button("Skip") { workout.skipRest() }.tint(coral)
                }
                .font(.caption.weight(.semibold))
            }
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
