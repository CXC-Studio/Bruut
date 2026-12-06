import SwiftUI

/// Step 7, the payoff: your first week (DESIGN.md "Onboarding", 7). The
/// program the answers picked, its line with the answers in it, the week
/// from today as squares in the day's colour with each day's lift initial,
/// readiness in one chip, and the first workout with its first three lifts.
/// Red when the first workout is today, violet when it is tomorrow (after
/// 8 PM). Change opens Programs. Home and Start both end onboarding.
struct OnboardingPayoff: View {
    let onStart: () -> Void
    let onHome: () -> Void

    @AppStorage(TodayWorkout.programKey) private var program = ""
    @AppStorage("goal") private var goal = 0
    @AppStorage("daysPerWeek") private var days = 4
    @State private var recovery = Recovery.shared
    @State private var showsPrograms = false

    /// After 8 PM the first workout is tomorrow. Screenshots pick with
    /// -obTomorrow.
    static var tomorrow: Bool {
        if Motion.uiTesting { return UserDefaults.standard.bool(forKey: "obTomorrow") }
        return Calendar.current.component(.hour, from: .now) >= 20
    }

    private var picked: TrainingProgram { TrainingProgram.named(program) ?? ProgramChoice.forYou }

    var body: some View {
        let p = picked
        let later = Self.tomorrow
        let tone: ObTone = later ? .violet : .red
        let day = Self.firstDay(p)
        let week = Self.week(p.week, startsTomorrow: later)
        let count = week.filter { $0.1 != nil }.count
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(Day.today)
                    .font(ObType.datePill)
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 14)
                    .frame(height: 36)
                    .background(Sprint.s2, in: .capsule)
                Spacer()
                Button { showsPrograms = true } label: {
                    HStack(spacing: 4) {
                        Text("Change").font(ObType.changePill)
                        ObIconView(icon: .chev, size: 14, tone: .plain(.white))
                    }
                    .foregroundStyle(Color.white)
                    .padding(.leading, 14)
                    .padding(.trailing, 10)
                    .frame(height: 36)
                    .background(Sprint.s2, in: .capsule)
                    .contentShape(MinHitShape())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("obChangeProgram")
            }
            .padding(.horizontal, 20)
            .frame(height: 44)

            ObCaps(text: "Your first week · picked for you", colour: tone.ink)
                .padding(.top, 14)
                .padding(.horizontal, 22)
            Text(p.name)
                .font(ObType.wide(38))
                .tracking(-0.035 * 38)
                .lineSpacing(-6)
                .foregroundStyle(Color.white)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
                .padding(.horizontal, 19)
                .accessibilityAddTraits(.isHeader)
            Text(Self.line(p, goal: goal))
                .font(ObType.sub)
                .foregroundStyle(Color.white.opacity(0.72))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 7)
                .padding(.horizontal, 22)
            weekRow(week, tone: tone)
                .padding(.top, 11)
                .padding(.horizontal, 22)
            Text("\(Text("\(count) days").font(ObType.sayBold).foregroundStyle(Color.white)) this week. The first is \(later ? "tomorrow" : "today").")
                .font(ObType.say)
                .foregroundStyle(Color.white.opacity(0.78))
                .padding(.top, 11)
                .padding(.horizontal, 22)
            readinessChip(later)
                .padding(.top, 10)
                .padding(.horizontal, 22)
            if let day {
                firstWorkout(day, program: p, tone: tone, later: later)
            }
            Spacer(minLength: 8)
            buttons(day, later: later)
                .padding(.horizontal, 16)
            if let day {
                Text(Self.footer(day, dumbbells: p.needs == .dumbbells))
                    .font(ObType.small)
                    .foregroundStyle(ObInk.quiet)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
            }
        }
        .padding(.bottom, 4)
        .sheet(isPresented: $showsPrograms) {
            NavigationStack {
                ProgramsView { showsPrograms = false }
            }
        }
    }

    // MARK: Pieces

    /// The week from today, seven 36 pt squares: training days in the
    /// day's colour with the lift's initial in black, today ringed in
    /// white, rest days #1D1D20.
    private func weekRow(_ week: [(String, Character?)], tone: ObTone) -> some View {
        HStack(spacing: 8) {
            ForEach(Array(week.enumerated()), id: \.offset) { i, d in
                VStack(spacing: 5) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(d.1 == nil ? Sprint.s2 : tone.ink)
                        if let letter = d.1 {
                            Text(String(letter))
                                .font(ObType.wide(14))
                                .tracking(-0.28)
                                .foregroundStyle(ObInk.black)
                        }
                    }
                    .frame(width: 36, height: 36)
                    .overlay {
                        if i == 0 {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(Color.white, lineWidth: 2)
                                .padding(-4)
                        }
                    }
                    Text(d.0)
                        .font(ObType.dayLetter)
                        .tracking(0.8)
                        .foregroundStyle(d.1 != nil || i == 0 ? Color.white : ObInk.quiet)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(d.0)\(i == 0 ? ", today" : ""), \(d.1 == nil ? "rest" : "training")")
            }
        }
    }

    /// Readiness in one line: the green Ready mark and the score with its
    /// nights, or a moon and "Readiness comes after a few nights".
    @ViewBuilder private func readinessChip(_ later: Bool) -> some View {
        if let today = recovery.today {
            HStack(spacing: 7) {
                if today.band == .ready {
                    ObIconView(icon: .ready, size: 21, tone: .emerald)
                } else {
                    Circle().fill(today.band.tint).frame(width: 14, height: 14).padding(.horizontal, 3.5)
                }
                Text("\(today.band.word) \(today.score)").font(ObType.chipState).foregroundStyle(Color.white)
                Text("· from \(recovery.nights.count) nights").font(ObType.chipQuiet).foregroundStyle(Color.white.opacity(0.66))
            }
            .padding(.leading, 5)
            .padding(.trailing, 12)
            .frame(height: 30)
            .background(Sprint.s2, in: .capsule)
            .accessibilityElement(children: .combine)
        } else {
            HStack(spacing: 8) {
                ObIconView(icon: .sleep, size: 21, tone: .violet)
                Text("Readiness comes after a few nights").font(ObType.changePill).foregroundStyle(Color.white.opacity(0.82))
            }
            .padding(.leading, 4)
            .padding(.trailing, 12)
            .frame(height: 30)
            .background(Sprint.s2, in: .capsule)
            .accessibilityElement(children: .combine)
        }
    }

    /// Today's (or TOMORROW's) workout: its name with "Day" in the day's
    /// colour, the stats, its first three lifts on a tile, the rest named.
    @ViewBuilder private func firstWorkout(_ day: TodayWorkout, program p: TrainingProgram, tone: ObTone, later: Bool) -> some View {
        if later {
            ObCaps(text: "Tomorrow", colour: tone.ink)
                .padding(.top, 18)
                .padding(.horizontal, 22)
        }
        Self.title(day.name, tone: tone)
            .font(ObType.wide(later ? 30 : 36))
            .tracking(-0.035 * (later ? 30 : 36))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.top, later ? 2 : 18)
            .padding(.horizontal, 19)
        StatsRow(stats: [AheadStat(value: "\(p.minutes)", word: "min"),
                         AheadStat(value: "\(day.items.count)", word: day.items.count == 1 ? "lift" : "lifts"),
                         AheadStat(value: "\(day.setCount)", word: "sets")], step: .figure)
            .padding(.top, 8)
            .padding(.horizontal, 22)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(day.items.prefix(3).enumerated()), id: \.offset) { _, item in
                liftRow(item, tone: tone)
            }
            if day.items.count > 3 {
                Text("+ " + day.items.dropFirst(3).map(\.lift.name).joined(separator: ", "))
                    .font(ObType.changePill)
                    .foregroundStyle(ObInk.grey)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
            }
        }
        .padding(.vertical, 4)
        .aheadTile()
        .padding(.top, 10)
        .padding(.horizontal, 16)
    }

    private func liftRow(_ item: TodayWorkout.Item, tone: ObTone) -> some View {
        let dumbbell = item.lift.kit.lowercased().contains("dumbbell")
        let sub = dumbbell ? (item.lift.hands == 1 ? "Dumbbell · one" : "Dumbbells · a pair") : item.lift.kit
        return HStack(spacing: 12) {
            ObIconView(icon: dumbbell ? .dumbbell : .barbell, size: 30, tone: tone).frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.lift.name).font(ObType.liftName).foregroundStyle(Color.white).lineLimit(1)
                Text(sub).font(ObType.rowLine).foregroundStyle(ObInk.grey).lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(item.scheme)
                .font(ObType.wide(14.5))
                .tracking(-0.43)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.leading, 12)
        .padding(.trailing, 16)
        .frame(height: 42)
        .overlay(alignment: .bottom) { TileRule() }
        .accessibilityElement(children: .combine)
    }

    /// Today: grey Home and white "Start squat day". Tomorrow: grey Train
    /// now and white Go to Home.
    private func buttons(_ day: TodayWorkout?, later: Bool) -> some View {
        HStack(spacing: 8) {
            if later {
                ObGrey(title: "Train now", action: onStart)
                    .frame(width: 120)
                    .accessibilityIdentifier("obTrainNow")
                ObPrimary("Go to Home", action: onHome)
                    .accessibilityIdentifier("obGoHome")
            } else {
                ObGrey(title: "Home", action: onHome)
                    .frame(width: 104)
                    .accessibilityIdentifier("obHome")
                ObPrimary(Self.startTitle(day), action: onStart) {
                    ObIconView(icon: .play, size: 15, tone: .plain(Sprint.onPrimary))
                }
                .accessibilityIdentifier("obStart")
            }
        }
    }

    // MARK: Words

    /// "Start squat day", or "Start workout" for a day with a long name.
    static func startTitle(_ day: TodayWorkout?) -> String {
        guard let name = day?.name, !name.contains("·"), name.count <= 14 else { return "Start workout" }
        return "Start \(name.lowercased())"
    }

    /// "Squat Day" with "Day" in the day's colour; other names whole, white.
    static func title(_ name: String, tone: ObTone) -> Text {
        let lower = name.lowercased()
        if lower.hasSuffix(" day") {
            let head = String(name.dropLast(4))
            return Text("\(Text(head + " ").foregroundStyle(Color.white))\(Text("Day").foregroundStyle(tone.ink))")
        }
        return Text(name).foregroundStyle(Color.white)
    }

    /// The program's one line with the answers in it: its first clause,
    /// what you train for, and the days.
    static func line(_ p: TrainingProgram, goal: Int) -> String {
        let blurb = p.blurb
        let cut = blurb.firstIndex { $0 == "," || $0 == "." } ?? blurb.endIndex
        let first = String(blurb[..<cut])
        let why = ["getting stronger", "building muscle", "losing fat and keeping muscle", "showing up"][min(3, max(0, goal))]
        let n = p.week.filter { $0 != "-" }.count
        return "\(first), for \(why), \(n) days a week."
    }

    /// "No weights yet. Your first sets find them." when the day has none
    /// planned; otherwise where the weights come from.
    static func footer(_ day: TodayWorkout, dumbbells: Bool) -> String {
        let weighed = day.items.contains { $0.top > 0 }
        if dumbbells { return "Every lift fits your pair. Your first sets find the weights." }
        return weighed ? "Weights from your estimates. Your first sets correct them." : "No weights yet. Your first sets find them."
    }

    /// The week from today (or tomorrow): the program's training days in
    /// their order, its rests between them, from its first training day.
    static func week(_ pattern: String, startsTomorrow: Bool, from date: Date = .now) -> [(String, Character?)] {
        let letters = Array(pattern)
        let first = letters.firstIndex { $0 != "-" } ?? 0
        var rotated: [Character] = (0..<letters.count).map { letters[(first + $0) % max(1, letters.count)] }
        if startsTomorrow { rotated.insert("-", at: 0) }
        let cal = Calendar.current
        return (0..<7).map { i in
            let d = cal.date(byAdding: .day, value: i, to: date) ?? date
            let name = String(d.formatted(.dateTime.weekday(.narrow)))
            let c = i < rotated.count ? rotated[i] : "-"
            return (name, c == "-" ? nil : c)
        }
    }

    /// Day 1 of the program as the logger will open it.
    static func firstDay(_ p: TrainingProgram) -> TodayWorkout? {
        let readiness = ProgramToday.readiness
        let wave = TodayWorkout.Wave(week: 0, day: 0, trainingMax: MainLift.squat.trainingMax, readiness: readiness, comeback: 0)
        let inputs = ProgramEngine.Inputs(kit: KitFit.kit, readiness: readiness, estimate: { ProgramEngine.estimate($0) },
                                          rack: Loading.dumbbellRack, stack: { Loading.step($0) })
        let run = ProgramProgress(program: p.id, perWeek: p.days.lowerBound, started: .now)
        let day = TodayWorkout.resolve(program: p, kitFits: true, wave: wave, base: { TodayWorkout.baseLift($0) },
                                       planName: "", plan: [],
                                       days: { prog in ProgramCatalog.plan(prog.id).flatMap { ProgramEngine.day($0, run: run, inputs: inputs) } })
        return day.isProgramDay ? day : nil
    }
}
