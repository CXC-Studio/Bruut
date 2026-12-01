import SwiftUI

/// The workout logger: one lift at a time, our own number pad, rest in a
/// strip above the pad. Never a popup over your sets.
struct LoggerView: View {
    @Environment(WorkoutSession.self) private var session
    @State private var showsDetail = false
    @State private var confirmClose = false

    private let keys: [NumberPad.Key] = [
        .init(id: "1"), .init(id: "2"), .init(id: "3"), .init(id: "−5", role: .fn),
        .init(id: "4"), .init(id: "5"), .init(id: "6"), .init(id: "+5", role: .fn),
        .init(id: "7"), .init(id: "8"), .init(id: "9"), .init(id: "last", label: "Last", role: .fn),
        .init(id: "⌫", role: .fn), .init(id: "0"), .init(id: "next", label: "Next", role: .go),
    ]

    var body: some View {
        @Bindable var session = session
        VStack(spacing: Space.g3) {
            topBar
            liftHeader
            setTable
            Spacer(minLength: 0)
            VStack(spacing: 6) {
                RestStrip()
                NumberPad(keys: keys, height: 46) { key in
                    switch key {
                    case "last": session.fillFromLast(session.activeSet)
                    case "next":
                        if session.field == .weight { session.focus(session.activeSet, .reps) } else { session.log() }
                    default: session.key(key)
                    }
                }
            }
            .padding(6)
            .background(Sprint.s1.opacity(0.6) as Color, in: .rect(cornerRadius: Radius.panel, style: .continuous))
        }
        .padding(.horizontal, Space.g3)
        .padding(.bottom, Space.g1)
        .background(Sprint.bg)
        .sheet(isPresented: $showsDetail) {
            LiftDetailSheet(lift: session.lift, restEndsAt: session.restEndsAt)
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: session.setsDone)
        .sensoryFeedback(.success, trigger: session.newRecords.count)
        .confirmationDialog("End this workout?", isPresented: $confirmClose, titleVisibility: .visible) {
            Button("Finish and save") { session.finish() }
            Button("Keep it running") { session.showsLogger = false }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It keeps running in the bar at the bottom if you leave it open.")
        }
    }

    private var topBar: some View {
        HStack(spacing: Space.g3) {
            IconButton(systemName: "chevron.down", label: "Minimise workout") { session.showsLogger = false }
                .accessibilityIdentifier("minimiseWorkout")
            HStack(spacing: 4) {
                Text(Mock.workoutName)
                Text("·")
                if let start = session.startedAt {
                    Elapsed(since: start).monospacedDigit()
                }
            }
            .font(.caption.weight(.semibold))
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("Finish") { session.finish() }
                .buttonStyle(.sprint(.secondary, .small))
                .accessibilityIdentifier("finishWorkout")
        }
        .padding(.top, Space.g2)
    }

    private var liftHeader: some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            HStack(alignment: .lastTextBaseline) {
                Button { showsDetail = true } label: {
                    HStack(spacing: 6) {
                        Text(session.lift.name).font(.display(30, .black)).textCase(.uppercase).lineLimit(1).minimumScaleFactor(0.7)
                        Image(systemName: "info.circle").font(.system(size: 16, weight: .semibold)).foregroundStyle(Sprint.muted)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(session.lift.name): history, records and how to")
                .accessibilityIdentifier("liftTitle")
                Spacer()
                Text("Best \(session.lift.best)").tCap()
            }
            if let p = session.partner(of: session.lift.id) {
                SupersetSwitch(partner: p.other, isFirst: p.isFirst)
            }
            HStack(spacing: Space.g2) {
                ForEach(Array(session.lifts.enumerated()), id: \.element.id) { i, lift in
                    let done = (session.sets[lift.id] ?? []).allSatisfy(\.done)
                    Button { withAnimation(Motion.calm) { session.select(i) } } label: {
                        Capsule()
                            .fill(i == session.liftIndex ? Sprint.coral : done ? Sprint.coral.opacity(0.45) : Sprint.s2)
                            .frame(height: 5)
                            .frame(maxWidth: .infinity, minHeight: 20)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(lift.name), lift \(i + 1) of \(session.lifts.count)")
                }
            }
        }
    }

    private var setTable: some View {
        VStack(spacing: Space.g1) {
            HStack(spacing: Space.g2) {
                Text("Set").frame(width: 28, alignment: .leading)
                Text("Last").frame(maxWidth: .infinity, alignment: .leading)
                Text("lb").frame(width: 64)
                Text("Reps").frame(width: 56)
                Color.clear.frame(width: 40, height: 1)
            }
            .tCap()
            ForEach(Array(session.currentSets.enumerated()), id: \.element.id) { i, set in
                SetRow(index: i, set: set)
            }
        }
        .animation(Motion.calm, value: session.liftIndex)
    }
}

private struct SetRow: View {
    @Environment(WorkoutSession.self) private var session
    let index: Int
    let set: SetEntry

    private var active: Bool { session.activeSet == index && !set.done }

    var body: some View {
        HStack(spacing: Space.g2) {
            Text("\(index + 1)").font(.display(20, .heavy)).monospacedDigit()
                .foregroundStyle(set.done ? Sprint.muted : Color.white)
                .frame(width: 28, alignment: .leading)
            Group {
                if set.isRecord {
                    Tag(text: "Record")
                } else {
                    Button("\(set.prevWeight) × \(set.prevReps)") { session.fillFromLast(index) }
                        .font(.subheadline.weight(.medium)).monospacedDigit()
                        .foregroundStyle(Sprint.muted)
                        .buttonStyle(.plain)
                        .accessibilityLabel("Copy last time, \(set.prevWeight) pounds for \(set.prevReps)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            cell("\(set.weight)", field: .weight, width: 64)
            cell("\(set.reps)", field: .reps, width: 56)
            Button {
                withAnimation(Motion.brisk) { session.log(index) }
            } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundStyle(set.done ? (set.isRecord ? Color.black : Sprint.coralInk) : Sprint.faint)
                    .frame(width: 40, height: 40)
                    .background(set.done ? (set.isRecord ? Sprint.gold : Sprint.coral) : Sprint.s2, in: .rect(cornerRadius: Radius.small, style: .continuous))
                    .scaleEffect(set.done ? 1 : 0.94)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(set.done ? "Set \(index + 1) logged" : "Log set \(index + 1)")
            .accessibilityIdentifier("check-\(index)")
        }
        .frame(minHeight: 48)
        .padding(.horizontal, Space.g2)
        .background(rowBackground, in: .rect(cornerRadius: Radius.control, style: .continuous))
    }

    private var rowBackground: Color {
        if set.isRecord { return Sprint.goldSoft }
        return active ? Sprint.s1 : Color.clear
    }

    private func cell(_ text: String, field: WorkoutSession.Field, width: CGFloat) -> some View {
        let focused = active && session.field == field
        return Button { session.focus(index, field) } label: {
            Text(text)
                .font(.display(22, .heavy)).monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(set.done ? Sprint.muted : Color.white)
                .frame(width: width, height: 38)
                .background(set.done ? Color.clear : Sprint.s2, in: .rect(cornerRadius: Radius.small, style: .continuous))
                .overlay {
                    if focused {
                        RoundedRectangle(cornerRadius: Radius.small, style: .continuous).strokeBorder(Sprint.coral, lineWidth: 2)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(field == .weight ? "\(text) pounds" : "\(text) reps")
    }
}

/// A1/A2 switch shown while the current lift is in a superset.
private struct SupersetSwitch: View {
    @Environment(WorkoutSession.self) private var session
    let partner: String
    let isFirst: Bool

    var body: some View {
        let first = isFirst ? session.lift.id : partner
        let second = isFirst ? partner : session.lift.id
        HStack(spacing: Space.g2) {
            chip("A1", id: first)
            chip("A2", id: second)
            Spacer(minLength: 0)
            if let r = session.supersetRound {
                Text("Round \(r.now) of \(r.of)").tCap()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("supersetSwitch")
    }

    private func chip(_ tag: String, id: String) -> some View {
        let on = session.lift.id == id
        let name = session.lifts.first { $0.id == id }?.name ?? id
        return Button {
            if let i = session.lifts.firstIndex(where: { $0.id == id }) {
                withAnimation(Motion.calm) { session.select(i) }
            }
        } label: {
            HStack(spacing: 4) {
                Text(tag).font(.caption.weight(.heavy))
                Text(name).font(.caption.weight(.semibold)).lineLimit(1)
            }
            .foregroundStyle(on ? Sprint.coralInk : Color.white)
            .padding(.horizontal, Space.g3)
            .frame(height: 28)
            .background(on ? Sprint.coral : Sprint.s2, in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(tag), \(name)")
    }
}

/// Rest lives here: counts down above the pad, −15, +15 and Skip, then
/// turns solid coral with the next set for a moment.
struct RestStrip: View {
    @Environment(WorkoutSession.self) private var session

    var body: some View {
        ZStack(alignment: .leading) {
            if let go = session.goLabel {
                HStack {
                    Text(go).font(.display(22, .black)).textCase(.uppercase)
                    Spacer()
                }
                .foregroundStyle(Sprint.coralInk)
                .padding(.horizontal, Space.g4)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Sprint.coral, in: .rect(cornerRadius: Radius.control, style: .continuous))
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
            } else if let end = session.restEndsAt, end > .now {
                resting(end)
            } else {
                idle
            }
        }
        .animation(Motion.calm, value: session.goLabel)
        .animation(Motion.calm, value: session.restEndsAt)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("restStrip")
    }

    private func resting(_ end: Date) -> some View {
        let start = end.addingTimeInterval(-TimeInterval(session.restTotal))
        return HStack(spacing: Space.g2) {
            Text("Rest").font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
            Countdown(start: start, end: end)
                .font(.display(24, .heavy)).monospacedDigit()
                .frame(width: 64, alignment: .leading)
            Spacer(minLength: 0)
            Button("−15") { session.adjustRest(-15) }.buttonStyle(.sprint(.secondary, .small)).accessibilityLabel("15 seconds less")
            Button("+15") { session.adjustRest(15) }.buttonStyle(.sprint(.secondary, .small)).accessibilityLabel("15 seconds more")
            Button("Skip") { session.skipRest() }.buttonStyle(.sprint(.tint, .small)).accessibilityIdentifier("skipRest")
        }
        .padding(.leading, Space.g4)
        .padding(.trailing, Space.g2)
        .frame(minHeight: 48)
        .background {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Sprint.s2
                    if !Motion.uiTesting {
                        ProgressView(timerInterval: start...end, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                            .progressViewStyle(.linear)
                            .tint(Sprint.coral.opacity(0.35))
                            .scaleEffect(x: 1, y: geo.size.height / 4, anchor: .center)
                    }
                }
            }
            .clipShape(.rect(cornerRadius: Radius.control, style: .continuous))
        }
    }

    private var idle: some View {
        HStack(spacing: Space.g2) {
            Text("Rest").font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
            Text(TimeInterval(session.restAfter(session.lift.id)).clock).font(.display(24, .heavy)).monospacedDigit()
            Spacer()
            Text(session.inSuperset ? "After both lifts" : "Starts when you log a set").tCap()
        }
        .padding(.horizontal, Space.g4)
        .frame(minHeight: 48)
        .background(Sprint.s2, in: .rect(cornerRadius: Radius.control, style: .continuous))
    }
}
