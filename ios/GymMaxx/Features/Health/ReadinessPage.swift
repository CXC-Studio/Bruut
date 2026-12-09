import SwiftUI

/// Readiness, opened from the tab's verdict (DESIGN.md, "Readiness"): the
/// tab's hero carried up unchanged ("Ready." with the score at the right,
/// the sentence, the gauge), why in plain words from last night's
/// readings, the readings against your 30-day normal, and this week's
/// scores. With no readiness it keeps the tab's no-data block word for
/// word, then what a reading would do and the week as trained.
struct ReadinessPage: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.openURL) private var openURL
    @State private var recovery = Recovery.shared
    @AppStorage(TodayWorkout.programKey) private var program = ""
    @AppStorage("firstWorkoutDone") private var firstDone = true

    var body: some View {
        let now = HomeDemo.now
        let train = TrainBoardState.make(now: now, session: session, program: program, firstDone: firstDone,
                                         restRecommended: DayKind.isRest)
        let name = HealthView.workoutName(train, session: session, now: now)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BackHeader(title: "Readiness", date: Day.header(now))
                    .padding(.bottom, 8)
                if let call = HealthCall.today {
                    content(call, day: train.today, name: name)
                } else {
                    quiet(train, name: name)
                }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8 * 3)
        }
        .scrollIndicators(.hidden)
        .aheadPage()
        .accessibilityIdentifier("readinessPage")
    }

    // MARK: With a reading

    private func content(_ call: HealthCall, day: TrainToday, name: String) -> some View {
        let days = ReadinessDays.scores(today: call.readiness)
        let readings = ReadingOrder.sorted(call.readings)
        let why = ReadingOrder.why(readings)
        return VStack(alignment: .leading, spacing: 0) {
            VerdictHero(call: call, sentence: HealthVerdict.sentence(band: call.verdict, day: day, name: name))
            if !why.isEmpty {
                Text(why)
                    .font(HealthLook.why)
                    .foregroundStyle(Sprint.faint)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 16)
                    .accessibilityIdentifier("readinessWhy")
            }
            if !readings.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    HealthTileHead(title: "Last night", trailing: Text("vs your 30-day normal"))
                        .padding(.bottom, 4)
                    ForEach(Array(readings.enumerated()), id: \.element.id) { i, r in
                        ReadingRow(reading: r)
                            .overlay(alignment: .bottom) { if i < readings.count - 1 { TileRule() } }
                    }
                }
                .padding(.leading, 16)
                .padding(.trailing, 16)
                .padding(.bottom, 6)
                .aheadTile()
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("readings")
                .padding(.top, 20)
            }
            VStack(alignment: .leading, spacing: 12) {
                HealthTileHead(title: "This week", trailing: ReadinessWeekRow.summary(days))
                ReadinessWeekRow(days: days)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
            .aheadTile()
            .padding(.top, 10)
            HealthFootnote(text: "Guidance, not a diagnosis. Bruut changes your plan only when two readings agree.")
                .padding(.top, 14)
        }
    }

    // MARK: No reading

    private func quiet(_ train: TrainBoardState, name: String) -> some View {
        let day = train.today
        let why = recovery.loaded
            ? HealthVerdict.quietWhy(asked: !recovery.needsAccess, nights: recovery.nights.count,
                                     lastNight: recovery.lastNight != nil, needed: Recovery.baselineNeeded + 1, day: day)
            : "Reading Apple Health…"
        return VStack(alignment: .leading, spacing: 0) {
            HealthQuietHero(caps: HealthVerdict.quietCaps(day: day, name: name),
                            title: HealthVerdict.quietTitle(day: day, name: name), why: why) {
                HealthConnectPill(recovery: recovery, openURL: openURL)
            }
            .padding(.top, 10)
            VStack(alignment: .leading, spacing: 0) {
                HealthTileHead(title: "What a reading would do", trailing: Text("from 3 readings"))
                    .padding(.bottom, 4)
                bandRow(.ready, range: "\(ReadinessBand.readyFrom) and up", does: "Runs as written.")
                    .overlay(alignment: .bottom) { TileRule() }
                bandRow(.hold, range: "\(ReadinessBand.holdFrom) – \(ReadinessBand.readyFrom - 1)", does: "Same weights,\none set lighter.")
                    .overlay(alignment: .bottom) { TileRule() }
                bandRow(.backOff, range: "Under \(ReadinessBand.holdFrom)", does: "Rest, or a\ntechnique day.")
            }
            .padding(.leading, 16)
            .padding(.trailing, 16)
            .padding(.bottom, 6)
            .aheadTile()
            .padding(.top, 22)
            VStack(alignment: .leading, spacing: 12) {
                HealthTileHead(title: "This week", trailing: HealthCounts.text([(train.week.done, "of \(train.week.target) trained")]))
                TrainedWeekSquares(trained: train.trained, today: train.todayIndex)
                Text("Each day takes its score here once readings arrive.")
                    .font(HealthLook.rowSub)
                    .foregroundStyle(Sprint.faint)
                    .lineLimit(2)
                    .minimumScaleFactor(0.9)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
            .aheadTile()
            .padding(.top, 10)
            HealthFootnote(text: "Reads sleep, HRV and resting heart rate. Not a diagnosis. Bruut changes your plan only when two readings agree.")
                .padding(.top, 14)
        }
        .accessibilityIdentifier("readinessEmpty")
    }

    /// A band and what it does: the band's colour as a 5 × 16 bar on a 14%
    /// tile, the word in its colour over its scores, what it does at the right.
    private func bandRow(_ band: ReadinessBand, range: String, does: String) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                .fill(band.tint)
                .frame(width: 5, height: 16)
                .frame(width: 34, height: 34)
                .background(band.tint.opacity(0.14), in: .rect(cornerRadius: 11, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(band.word).font(HealthLook.rowName.weight(.bold)).foregroundStyle(band.tint)
                Text(range).font(HealthLook.rowNote).foregroundStyle(Sprint.faint)
            }
            Spacer(minLength: Space.g2)
            Text(does)
                .font(HealthLook.rowQuiet)
                .foregroundStyle(Color.white)
                .multilineTextAlignment(.trailing)
                .fixedSize()
        }
        .frame(minHeight: 52)
        .accessibilityElement(children: .combine)
    }
}

/// The week as Home draws it, Monday first, 40 tall: green with a dark
/// tick on a day trained, today `#232327` with a 2 pt white ring, its
/// letter and a dot, the rest white 5% with the letter at 42%.
struct TrainedWeekSquares: View {
    let trained: Set<Int>
    let today: Int

    private static let letters = ["M", "T", "W", "T", "F", "S", "S"]

    var body: some View {
        HStack(spacing: 7) {
            ForEach(0..<7, id: \.self) { i in
                let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                ZStack {
                    if trained.contains(i) {
                        shape.fill(Sprint.green)
                        Image(systemName: "checkmark")
                            .font(.footnote.weight(.black))
                            .foregroundStyle(BoardPalette.greenInk)
                    } else if i == today {
                        shape.fill(HealthLook.tag)
                        VStack(spacing: 3) {
                            Text(Self.letters[i]).font(.caption2.weight(.bold)).foregroundStyle(Color.white)
                            Circle().fill(Color.white).frame(width: 4, height: 4)
                        }
                    } else {
                        shape.fill(Color.white.opacity(0.05))
                        Text(Self.letters[i]).font(.caption2.weight(.bold)).foregroundStyle(Color.white.opacity(0.42))
                    }
                    if i == today { shape.strokeBorder(Color.white, lineWidth: 2) }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 40)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("This week: \(trained.count) trained")
    }
}
