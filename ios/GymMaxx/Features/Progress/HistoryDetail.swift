import SwiftUI

struct WorkoutDetailView: View {
    let workout: CalendarWorkout
    @Environment(WorkoutSession.self) private var session
    @State private var sharing = false
    @State private var editing = false
    @State private var revision = 0
    @State private var expanded: Set<String> = []

    var body: some View {
        let _ = revision
        let date = workout.start
        let logs = TrainingLog.verifiedVisits(TrainingLog.logs, now: HomeDemo.now).filter { $0.date <= date }
        let receipt = logs.first { $0.date == date }
        let sets = PlateWall.currentSets(now: HomeDemo.now).filter { $0.date <= date && $0.dropOf == nil }
        let visits = Dashboard.visits(logs, sets: sets, calendar: TrainingLog.calendar).values.flatMap { $0 }
        let previous = CalendarWorkout.lastTimes(visits)[date]
        let records = PlateWall.current(now: HomeDemo.now).filter { $0.date == date }
        let muscles = MuscleActivity.setsPerMuscle(workout.liftSets.flatMap(\.sets), now: date, days: 1)
        let log = TrainingCalendar(visits: logs.map(\.date), now: date, calendar: TrainingLog.calendar)
        let facts = "\(countLabel(workout.lifts.count, "exercise")) · \(workout.timeLine)\nWorkout \(logs.count) · \(log.streak)-week streak"
        ProgressDetailPage(title: workout.title, eyebrow: ProgressInk.day(date), facts: facts,
                           action: AnyView(share), besideTitle: AnyView(figure(muscles))) {
            result(previous: previous, records: records)
            if workout.liftSets.isEmpty {
                Text(workout.topSet ?? "Sets weren’t saved for this workout.").progressCaption().progressCard()
            } else {
                lifts(sets: sets, records: records)
                breakdown(visits: visits, muscles: muscles)
            }
            actions(sets: sets, receipt: receipt)
        }
        .sheet(isPresented: $sharing) {
            ShareCardView(workout: StoryWorkout.past(workout)).bruutSheet()
        }
        .sheet(isPresented: $editing) {
            NoteSheet(title: "Workout note", detail: workout.title, initial: receipt?.note) { note in
                guard let receipt, TrainingLog.setNote(note, forWorkoutAt: date, sessionID: receipt.sessionID, previousNote: receipt.note) else { return false }
                revision += 1
                return true
            }
        }
    }

    private var share: some View {
        Button { sharing = true } label: {
            Image(systemName: "square.and.arrow.up").progressKey()
        }
        .accessibilityLabel("Share workout").accessibilityIdentifier("sharePastWorkout")
    }

    @ViewBuilder private func figure(_ muscles: [Muscle: Double]) -> some View {
        if !muscles.isEmpty {
            HStack(spacing: 0) {
                StoryMuscleFigure(side: .front, sets: muscles)
                StoryMuscleFigure(side: .back, sets: muscles)
            }.frame(width: 78, height: 82)
        }
    }

    private func result(previous: CalendarWorkout?, records: [RecordPlate]) -> some View {
        let short = TrainingCalendar.short(lifts: workout.lifts)
        let lead = RecordPlate.lead(records, calendar: TrainingLog.calendar)
        let minutes = workout.elapsed.map { Int(($0 / 60).rounded()) }
        let lastMinutes = previous?.elapsed.map { Int(($0 / 60).rounded()) }
        let timeChange = minutes.flatMap { value in lastMinutes.map { value - $0 } }
        let setChange = previous.flatMap { $0.sets > 0 && workout.sets > 0 ? workout.sets - $0.sets : nil }
        let volumeChange = previous.map { Units.whole(workout.volume) - Units.whole($0.volume) }
        return VStack(alignment: .leading, spacing: 12) {
            if let lead {
                HStack(spacing: 16) {
                    HomeGoldPlate(size: 66)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("NEW RECORD").font(ProgressLook.rise).foregroundStyle(ProgressInk.gold)
                        Text(ProgressInk.name(lead.lift)).font(.headline)
                        Text(lead.fullText).font(TileType.number(21)).foregroundStyle(ProgressInk.gold)
                    }
                }
                if !short {
                    let more = records.count > 1 ? " · \(records.count - 1) more that day" : ""
                    Text(lead.line + more).progressCaption()
                }
                TileRule()
            }
            HStack(alignment: .top, spacing: 6) {
                number("Time", workout.durationText ?? "—", delta: timeChange, unit: "min", alignment: .leading)
                number("Sets", workout.sets == 0 ? "—" : String(workout.sets), delta: setChange, unit: "sets", alignment: .center)
                number("Volume", "\(Units.total(workout.volume)) \(Units.current.symbol)", delta: volumeChange,
                       unit: Units.current.symbol, alignment: .trailing)
            }
            if !short, let previous {
                Text("Against your last \(previous.title), \(ProgressInk.day(previous.start))").progressCaption()
            }
        }.progressCard(gold: lead != nil)
    }

    private func number(_ label: String, _ value: String, delta: Int?, unit: String, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 4) {
            Text(label.uppercased()).font(.caption.bold()).foregroundStyle(BruutColor.grey1)
            Text(value).font(TileType.number(17)).lineLimit(1).minimumScaleFactor(0.7)
            if let delta {
                Text(delta == 0 ? "Same" : "\(WorkoutText.signed(delta)) \(unit)")
                    .font(ProgressLook.rowRest)
                    .foregroundStyle(label == "Volume" && delta > 0 ? BruutColor.green : .white)
            }
        }
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .top))
        .accessibilityElement(children: .combine)
    }

    private func lifts(sets: [LoggedSet], records: [RecordPlate]) -> some View {
        let count = records.isEmpty ? "" : " · " + countLabel(records.count, "record")
        return VStack(spacing: 10) {
            ProgressHeading(text: countLabel(workout.liftSets.count, "lift") + count)
            VStack(spacing: 0) {
                ForEach(workout.summaries) { lift in
                    if lift.id != workout.summaries.first?.id { TileRule() }
                    let open = expanded.contains(lift.id)
                    let record = records.contains { $0.lift.lowercased() == lift.id }
                    Button {
                        if open { expanded.remove(lift.id) } else { expanded.insert(lift.id) }
                    } label: {
                        HStack(spacing: 10) {
                            ProgressFigure(lift: lift.name, record: record)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(ProgressInk.name(lift.name)).font(ProgressLook.sentence).progressLine()
                                Text(lift.board.sets + (lift.style == .pair ? " · each hand" : lift.style == .assisted ? " · assist" : "")).progressCaption()
                            }
                            Spacer(minLength: 0)
                            let unit = lift.board.number == "BW" ? "" : " " + Units.current.symbol
                            Text("\(Text(lift.board.number).font(TileType.number(16)))\(Text(unit).font(ProgressLook.rise))")
                                .foregroundStyle(record ? ProgressInk.gold : .white).fixedSize()
                            Image(systemName: open ? "chevron.up" : "chevron.down").font(.caption.bold()).foregroundStyle(BruutColor.grey1)
                        }.frame(minHeight: 64).contentShape(.rect)
                    }
                    .accessibilityIdentifier("pastLift-" + lift.id)
                    .accessibilityLabel(lift.spoken)
                    .accessibilityValue(open ? "Expanded" : "Collapsed")
                    if open { table(lift, sets: sets) }
                }
            }.progressCard(vertical: 2)
        }.padding(.top, 8)
    }

    /// Only show one prior top, and only for the same verified setup.
    private func previousTop(_ summary: LiftSummary, sets: [LoggedSet]) -> String? {
        guard let lift = LiftKit.lift(named: summary.name),
              let current = summary.sets.first,
              LiftHistory.compatible(summary.sets, with: lift).count == summary.sets.count,
              summary.sets.allSatisfy({ $0.stationID == current.stationID && $0.exerciseID == current.exerciseID })
        else { return nil }
        let earlier = sets.filter {
            $0.date < workout.start && $0.lift.lowercased() == summary.id &&
            $0.exerciseID == current.exerciseID && $0.stationID == current.stationID &&
            $0.equipment == current.equipment && $0.gymKind == current.gymKind &&
            $0.unilateral == current.unilateral && $0.hands == current.hands
        }
        let same = LiftHistory.compatible(earlier, with: lift)
        guard let date = same.map(\.date).max(),
              let row = LiftHistory.topComparable(same.filter { $0.date == date }, for: lift) else { return nil }
        return "Previous top · \(ProgressInk.day(date)) · " + AllLifts.savedLine(row, style: summary.style)
    }

    private func table(_ lift: LiftSummary, sets: [LoggedSet]) -> some View {
        VStack(spacing: 8) {
            if let previous = previousTop(lift, sets: sets) {
                Text(previous).progressCaption().frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Text("SET").frame(width: 30)
                Text("SAVED").frame(maxWidth: .infinity)
                Image(systemName: "checkmark").frame(width: 44)
            }.font(ProgressLook.actionChevron).foregroundStyle(BruutColor.grey1)
            ForEach(lift.rows) { row in
                savedRow(row, lift: lift)
            }
            NavigationLink { LiftPage(name: lift.name) } label: {
                HStack { Text("Lift history").font(.subheadline.bold()); Spacer(); TileChevron() }
                    .frame(minHeight: 44).contentShape(.rect)
            }
        }.padding(.bottom, 8)
    }

    private func savedRow(_ row: WorkoutSetRow, lift: LiftSummary) -> some View {
        let saved: String = AllLifts.savedLine(lift.sets[row.number - 1], style: lift.style)
        let tint: Color = row.record ? ProgressInk.gold : BruutColor.green
        let fill: Color = tint.opacity(row.record ? 0.3 : 0.2)
        let shape = RoundedRectangle(cornerRadius: 12)
        let effort: String = row.rpe.map { ", RPE " + $0 } ?? ""
        let record: String = row.record ? ", record" : ""
        let spoken: String = "Set \(row.number), \(saved)\(effort)\(record)"
        return HStack {
            Text(String(row.number)).frame(width: 30)
            VStack(spacing: 3) {
                Text(saved).font(Font.subheadline.bold())
                if let rpe = row.rpe { Text("RPE \(rpe)").progressCaption() }
            }.frame(maxWidth: .infinity)
            Image(systemName: "checkmark").fontWeight(.bold).foregroundStyle(Color.black)
                .frame(width: 44, height: 48).background(tint, in: shape)
        }
        .background(fill, in: shape)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("pastSet-\(row.number)")
        .accessibilityLabel(Text(spoken))
    }

    private func breakdown(visits: [CalendarWorkout], muscles: [Muscle: Double]) -> some View {
        let recent = visits.filter { $0.name == workout.name && !workout.isNamedByLifts }
            .sorted { $0.start < $1.start }.suffix(6)
        let peak = max(1, recent.map(\.volume).max() ?? 0)
        return HStack(alignment: .top, spacing: 8) {
            if recent.count > 1 {
                VStack(alignment: .leading, spacing: 10) {
                    ProgressHeading(text: "Last \(recent.count) · \(workout.title)")
                    Text("\(Units.total(workout.volume)) \(Units.current.symbol)").font(TileType.number(16))
                    HStack(alignment: .bottom) {
                        ForEach(recent) { w in
                            RoundedRectangle(cornerRadius: 4).fill(w.start == workout.start ? BruutColor.green : .white.opacity(0.2))
                                .frame(height: 40 * CGFloat(max(0, w.volume)) / CGFloat(peak))
                                .accessibilityLabel("\(ProgressInk.day(w.start)), \(Units.total(w.volume)) \(Units.current.symbol)")
                        }
                    }
                }.progressCard()
            }
            if !muscles.isEmpty {
                VStack(spacing: 6) {
                    ProgressHeading(text: "Sets by muscle")
                    ForEach(muscles.keys.sorted { muscles[$0, default: 0] > muscles[$1, default: 0] }.prefix(4)) { muscle in
                        HStack {
                            Text(muscle.name)
                            Spacer()
                            Text(Units.trim(muscles[muscle, default: 0]))
                        }.font(.caption.bold())
                    }
                }.progressCard()
            }
        }
    }

    private func actions(sets: [LoggedSet], receipt: WorkoutLog?) -> some View {
        let rows = sets.filter { $0.date == workout.start }
        return VStack(alignment: .leading, spacing: 0) {
            if let past = PastWorkout.recent(limit: 1, sets: rows).first, !session.isActive, TrainingMode.canTrain {
                Button { session.start(repeating: past) } label: {
                    Label("Repeat \(workout.title)", systemImage: "play.fill").frame(minHeight: 48)
                }
                TileRule()
            }
            if let receipt {
                Button { editing = true } label: {
                    Label(receipt.note == nil ? "Add a note" : "Edit note", systemImage: "square.and.pencil").frame(minHeight: 48)
                }
                .accessibilityIdentifier("pastWorkoutNote")
                if let note = receipt.note { Text(note).progressCaption().padding(.bottom, 8) }
            }
        }.font(.headline).progressCard(vertical: 4)
    }
}
