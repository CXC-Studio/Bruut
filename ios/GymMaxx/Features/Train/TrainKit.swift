import SwiftUI

enum TrainKit {
    static let row = TileType.words(15, .semibold)
    static let action = TileType.words(15, .heavy)
    static let note = TileType.words(12, .semibold)
    static let chip = TileType.words(12, .bold)
    static let caps = TileType.words(11, .bold)
    static let muscle = TileType.words(16, .semibold)
    static let play = TileType.words(13)
    static let muted = Color(red: 185/255, green: 185/255, blue: 191/255)
    static let label = Color(red: 157/255, green: 157/255, blue: 165/255)
    static let red = Color(red: 1, green: 42/255, blue: 20/255)
    static let green = Color(red: 47/255, green: 214/255, blue: 123/255)
    static let key = Color(white: 0.13)
    /// Train's hero name (owner, 2026-12-11, option ii and "long names"):
    /// one size per program, the largest of 40 / 34 / 28 at which every name
    /// that fits beside the barbell at 28 fits on one line; a name too long
    /// for that drops the barbell and runs full width at 26 (24 on the SE),
    /// without changing the other days' size.
    static func heroFit(name: String, names: [String], beside: CGFloat, small: Bool,
                        measure: (String, CGFloat) -> CGFloat = { TrainKit.width($0, size: $1) }) -> (size: CGFloat, withBar: Bool) {
        let ordinary = names.filter { measure($0, 28) <= beside }
        guard measure(name, 28) <= beside else { return (small ? 24 : 26, false) }
        let size = [CGFloat(40), 34, 28].first { size in ordinary.allSatisfy { measure($0, size) <= beside } } ?? 28
        return (size, true)
    }
    static func width(_ name: String, size: CGFloat) -> CGFloat {
        let face = UIFont(name: AheadFont.bold, size: size) ?? .systemFont(ofSize: size, weight: .heavy)
        return (name as NSString).size(withAttributes: [.font: face, .kern: -size * 0.04]).width
    }
    static func valid(_ name: String) -> Bool {
        let clean = TrainLayout.normalized(name)
        return clean.count <= 42 && TrainLayout.fits(clean) { word in
            (word as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: 15, weight: .semibold)]).width <= 153.5
        } && TrainLayout.fits(clean) { width($0, size: 24) <= 310 }
    }
    static func last(_ name: String, logs: [WorkoutLog]) -> Date? {
        logs.lazy.filter { $0.name?.lowercased() == name.lowercased() }.map(\.date).max()
    }
    static func date(_ day: Date) -> String { day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) }
    static func suggestedRoutine(now: Date, logs: [WorkoutLog]) -> SavedPlan? {
        let plans = SavedRoutines.all
        let cutoff = TrainingLog.calendar.date(byAdding: .day, value: -28, to: now) ?? now
        let dates = plans.map { last($0.name, logs: logs) }
        return TrainLayout.suggestion(lastDates: dates, since: cutoff).map { plans[$0] }
    }
    static func routineItems(_ plan: SavedPlan) -> [TodayWorkout.Item] {
        LiftHistory.withSnapshot {
            plan.liftList.map { lift in
                let ready = WorkoutSession.preparedForPlan(lift)
                let rows = WorkoutSession.planned(ready, readiness: nil).sets
                return TodayWorkout.Item(lift: ready, sets: rows.map { .init(weight: $0.weight, reps: $0.reps) })
            }
        }
    }
    static func week(_ workout: TodayWorkout) -> Int? {
        workout.week.map { $0 + 1 }
    }
    static func summary(_ count: Int, _ sets: Int) -> String {
        "\(count) \(count == 1 ? "lift" : "lifts") · \(sets) \(sets == 1 ? "set" : "sets")"
    }
}

extension View {
    func trainPanel() -> some View {
        self.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(red: 17/255, green: 17/255, blue: 19/255), in: RoundedRectangle(cornerRadius: 22))
            .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(0.13)) }
    }
    func trainCaps() -> some View {
        self.font(TrainKit.caps).tracking(0.95).textCase(.uppercase).foregroundStyle(TrainKit.label)
            .progressLine()
    }
}

struct TrainKey: View {
    let title: String
    var primary = true
    var body: some View {
        HStack(spacing: 10) {
            if primary { Image(systemName: "play.fill").font(TrainKit.play) }
            Text(title.uppercased()).font(TrainKit.action).tracking(1)
        }
        .frame(maxWidth: .infinity, minHeight: 52)
        .foregroundStyle(primary ? Color.black : .white)
        .background(primary ? TrainKit.red : TrainKit.key, in: RoundedRectangle(cornerRadius: 14))
    }
}

struct TrainFold: View {
    let names: [String]
    var library = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(names.count) more lifts").font(TrainKit.row)
                    GeometryReader { geo in
                        Text(TrainLayout.summary(names) { text in
                            (text as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: 12, weight: .semibold)]).width <= geo.size.width
                        }).font(TrainKit.note).foregroundStyle(TrainKit.muted)
                    }.frame(height: 15)
                }
                Image(systemName: "chevron.down").foregroundStyle(TrainKit.muted)
            }
            .padding(.leading, library ? 52 : 0)
            .frame(minHeight: library ? 63 : 46).contentShape(.rect)
            .overlay(alignment: .bottom) { TrainRule() }
        }.buttonStyle(.plain).accessibilityLabel("Show \(names.count) more lifts").accessibilityIdentifier("trainExpand")
    }
}

struct TrainTarget: View {
    let item: TodayWorkout.Item
    var library = false
    var body: some View {
        let lift = item.lift
        let weight = lift.boardWeight(item.top)
        let details = TrainCardWords.sets(item.sets.map { (weight: $0.weight, reps: $0.reps, allOut: $0.allOut) })
        let qualifier = weight.unit == "assist" ? " assist" : weight.unit == "each" ? " each hand" : ""
        let subtitle = details.map { Units.current.symbol + qualifier + " · " + $0 }
            ?? lift.eachHand(item.scheme, top: item.top)
        HStack(spacing: 12) {
            if library { LiftThumb(name: lift.name, glyph: lift.glyph, size: 40) }
            VStack(alignment: .leading, spacing: 2) {
                Text(HomeLiftName.shown(lift.name)).font(TrainKit.row)
                Text(subtitle)
                    .font(TrainKit.note).foregroundStyle(TrainKit.muted)
            }.fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if details == nil {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(weight.value).font(TileType.number(16))
                    if item.top > 0 {
                        Text(Units.current.symbol + (weight.unit == "assist" ? " assist" : ""))
                            .font(TrainKit.note).foregroundStyle(TrainKit.muted)
                    }
                }.fixedSize()
            }
        }.frame(minHeight: library ? 63 : 46).contentShape(.rect)
            .overlay(alignment: .bottom) { TrainRule() }
    }
}

struct TrainBarbell: View {
    let progress: Double
    var body: some View {
        Canvas { context, _ in
            context.fill(Path(roundedRect: CGRect(x: 0, y: 19, width: 96, height: 3), cornerRadius: 1), with: .color(Color(white: 0.35)))
            for index in 0..<6 {
                let height = CGFloat(26 + index % 3 * 7)
                let x = CGFloat(3 + index % 3 * 8)
                let box = CGRect(x: index < 3 ? x : 90 - x, y: (40 - height) / 2, width: 6, height: height)
                let lit = Double(index + 1) <= progress * 6
                context.fill(Path(roundedRect: box, cornerRadius: 1.5), with: .color(lit ? TrainKit.green : Color(white: 0.4)))
            }
        }.frame(width: 96, height: 40).accessibilityHidden(true)
    }
}

/// Open a unique visit directly. If a date holds several visits, let
/// the user choose between them on the calendar.
struct TrainingVisitPage: View {
    let date: Date
    var exact = false
    var body: some View {
        let now = HomeDemo.now
        let logs = TrainingLog.verifiedVisits(TrainingLog.logs, now: now)
        let visits = logs.filter { exact ? $0.date == date : TrainingLog.calendar.isDate($0.date, inSameDayAs: date) }
        if visits.count == 1, let log = visits.first {
            let sets = PlateWall.currentSets(now: now).filter { $0.date == log.date }
            WorkoutDetailView(workout: CalendarWorkout(log: log, sets: sets))
        } else {
            WorkoutCalendarView(focus: date)
        }
    }
}
