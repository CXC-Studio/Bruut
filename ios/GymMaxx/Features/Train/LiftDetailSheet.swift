import SwiftUI

/// History, records and how to for one lift. Opens over the logger too,
/// with the rest countdown in its header so you never lose your place.
///
/// Every number here comes from the sets logged on this phone, through one
/// `LiftSeries` built when the sheet opens. A lift with none shows an empty
/// state, never the demo's figures. UI tests (`-uiTesting`) get a fixed demo
/// history made from the demo lift instead, so the screenshots match.
struct LiftDetailSheet: View {
    enum Pane: String, CaseIterable, Identifiable { case history = "History", records = "Records", how = "How to"; var id: Self { self } }

    let lift: Lift
    var footer = "Back to sets"
    var restEndsAt: Date?
    @State private var pane: Pane = .history
    /// Built once per sheet; the time machine scrubs over it.
    @State private var series: LiftSeries
    @State private var showLoad = false
    @Environment(\.dismiss) private var dismiss

    /// `startPane` picks the section it opens on: the logger's drawing opens How to.
    init(lift: Lift, footer: String = "Back to sets", restEndsAt: Date? = nil, startPane: Pane = .history) {
        self.lift = lift
        self.footer = footer
        self.restEndsAt = restEndsAt
        _pane = State(initialValue: startPane)
        _series = State(initialValue: LiftSeries.forSheet(lift))
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: Space.g4) {
                HStack(alignment: .center, spacing: Space.g3) {
                    LiftThumb(name: lift.name, glyph: lift.glyph, size: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Caps(text: "\(lift.kitLabel) · \(lift.primary)", color: Sprint.coral)
                        Text(lift.name).font(.display(28, .heavy)).textCase(.uppercase)
                            .lineLimit(2).minimumScaleFactor(0.7)
                    }
                    Spacer(minLength: Space.g2)
                    if Self.showsLoad(lift) {
                        // Look only: the rack or the loaded bar for today's weight.
                        IconButton(systemName: lift.equipment == .dumbbell ? "dumbbell.fill" : "scalemass.fill",
                                   label: loadLabel) { showLoad = true }
                            .accessibilityIdentifier("liftLoad")
                    }
                    CloseButton { dismiss() }
                }
                if let restEndsAt, restEndsAt > .now {
                    Label { Countdown(start: .now, end: restEndsAt).monospacedDigit() } icon: { Image(systemName: "timer") }
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, Space.g2).padding(.vertical, 4)
                        .foregroundStyle(Sprint.coral)
                        .background(Sprint.coralSoft, in: .capsule)
                        .accessibilityLabel("Rest running")
                }
                if !series.isEmpty {
                    HeroStatTray(stats: stats)
                }
                Picker("Section", selection: $pane) {
                    ForEach(Pane.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("liftPane")
            }
            .padding(.horizontal, Space.g4)
            .padding(.top, Space.g5)
            .padding(.bottom, Space.g3)

            ScrollView {
                Group {
                    switch pane {
                    case .history: history
                    case .records: records
                    case .how: how
                    }
                }
                .padding(.horizontal, Space.g4)
                .padding(.bottom, Space.g4)
                .transition(.opacity)
            }
            .scrollIndicators(.hidden)
            .animation(Motion.calm, value: pane)

            Button(footer) { dismiss() }
                .buttonStyle(.sprint())
                .padding(.horizontal, Space.g4)
                .padding(.bottom, Space.g2)
        }
        .background(Sprint.bg)
        .onChange(of: lift.id) { series = LiftSeries.forSheet(lift) }
        .sheet(isPresented: $showLoad) {
            LoadDetailSheet(lift: lift, weight: lift.today)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
    }

    // MARK: Load

    /// Barbell and dumbbell lifts with a weight get the load sheet, look only.
    static func showsLoad(_ lift: Lift) -> Bool {
        (lift.equipment == .barbell || lift.equipment == .dumbbell) && (lift.today > 0)
    }

    private var loadLabel: String {
        lift.equipment == .barbell ? "Plates for \(lift.today) pounds" : "Dumbbells for \(lift.today) pounds"
    }

    // MARK: Header numbers

    /// Est. max, best set, and the estimate's change over 12 weeks (or the
    /// session count when there isn't one), all from the logged sets.
    private var stats: [(value: String, label: String)] {
        var out: [(value: String, label: String)] = []
        if let e = series.bestEstimate?.estimate {
            out.append((value: "\(e)", label: lift.isPair ? "Est max each" : "Est max lb"))
        }
        if let b = series.bestSet {
            out.append((value: series.compactSet(b.top), label: "Best set"))
        }
        if let g = series.estimateChange(weeks: 12) {
            out.append((value: g > 0 ? "+\(g)" : "\(g)", label: "12 weeks"))
        } else {
            let n = series.sessions.count
            out.append((value: "\(n)", label: n == 1 ? "Session" : "Sessions"))
        }
        return out
    }

    private var noHistory: some View {
        EmptyState(systemImage: "chart.xyaxis.line", title: "No history yet",
                   message: "Log this lift to start its history.")
            .accessibilityIdentifier("liftNoHistory")
    }

    // MARK: History

    private var history: some View {
        Group {
            if series.isEmpty {
                noHistory
            } else {
                // A new lift starts the time machine afresh.
                StrengthHistoryView(series: series)
                    .id(lift.id)
            }
        }
        .padding(.top, Space.g2)
    }

    // MARK: Records

    @ViewBuilder
    private var records: some View {
        if series.isEmpty {
            noHistory
                .padding(.top, Space.g2)
        } else {
            recordsList
        }
    }

    private var recordsList: some View {
        VStack(alignment: .leading, spacing: Space.g5) {
            ListCard {
                if let b = series.bestSet {
                    recordRow(bestTitle, LiftSeries.shortDay(b.date), series.compactSet(b.top),
                              unit: lift.equipment == .bodyweight ? "" : series.unit(.topSet), kind: "Lifted")
                }
                if let e = series.bestEstimate, let value = e.estimate, let from = e.estimateFrom {
                    recordRow("Estimated max", "From \(series.compactSet(from)) · \(LiftSeries.shortDay(e.date))", "\(value)",
                              unit: series.unit(.estimate), kind: "Estimated")
                }
                if let v = series.mostVolume {
                    recordRow("Most volume in a session", "\(LiftSeries.shortDay(v.date)) · \(volumeNote)", v.volume.grouped,
                              kind: "Lifted", divider: false)
                }
            }
            if series.hasEstimate {
                Text("Only sets of 1 to 10 reps count toward the estimate. Estimated or lifted is always labelled.").tSub()
            }
            if levelsOn, estimate > 0,
               let main = MainLift.allCases.first(where: { $0.exercise == lift.name || ($0 == .press && lift.name.contains("OHP")) }),
               let level = SmartSets.level(lift: main.rawValue, estimated: estimate, bodyweight: Double(Loading.bodyweight)) {
                StrengthLevelRow(lift: main.rawValue, level: level)
            }
            let bests = series.repBests
            if !bests.isEmpty {
                VStack(alignment: .leading, spacing: Space.g2) {
                    Caps(text: "Best weight for reps")
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.g2), count: 3), spacing: Space.g2) {
                        ForEach(bests, id: \.reps) { r in
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(alignment: .firstTextBaseline, spacing: 3) {
                                    Text("\(r.weight)").font(.display(26, .heavy)).monospacedDigit()
                                    UnitText(lift.isPair ? "lb each" : "lb")
                                }
                                Caps(text: r.reps == 1 ? "1 rep" : "\(r.reps)+ reps")
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(Space.g3)
                            .background(Sprint.s1, in: .rect(cornerRadius: 14, style: .continuous))
                            .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.05), lineWidth: 1) }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
        }
        .padding(.top, Space.g2)
    }

    @AppStorage("levelsOn") private var levelsOn = true

    /// The best estimate from any logged set of 1 to 10 reps.
    private var estimate: Int { series.bestEstimate?.estimate ?? 0 }

    private var bestTitle: String {
        switch series.rule {
        case .assist: "Least assist"
        case .reps: "Most reps"
        case .load: "Heaviest set"
        }
    }

    private var volumeNote: String {
        guard lift.isPair else { return "weight × reps, all sets" }
        return lift.equipment == .kettlebell ? "both bells, all sets" : "both dumbbells, all sets"
    }

    private func recordRow(_ title: String, _ sub: String, _ value: String, unit: String = "lb", kind: String, divider: Bool = true) -> some View {
        Row(divider: divider) {
            VStack(alignment: .leading, spacing: Space.g1) {
                HStack(spacing: 6) {
                    Text(title).tTitle()
                    Tag(text: kind, tint: kind == "Estimated" ? Sprint.muted : Sprint.gold)
                }
                Text(sub).tSub()
            }
        } trailing: {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).nM()
                if !unit.isEmpty { UnitText(unit) }
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: How to

    private var how: some View {
        VStack(alignment: .leading, spacing: Space.g4) {
            // The lift itself, drawn: three poses on a slow loop. The
            // muscle map sits under it and says what it works.
            if let slug = ExerciseArt.slug(for: lift.name) {
                ExerciseArtLoop(slug: slug)
                    .frame(height: 220)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Space.g3)
                    .background(Sprint.s1, in: .rect(cornerRadius: Radius.panel, style: .continuous))
            }
            HStack(alignment: .center, spacing: Space.g4) {
                MuscleMapView(mode: .sets, week: Muscle.works(primary: lift.primary, secondary: lift.secondary),
                              selected: .constant(nil), interactive: false)
                    .frame(height: ExerciseArt.slug(for: lift.name) == nil ? 150 : 110)
                VStack(alignment: .leading, spacing: Space.g2) {
                    Text("Works").tCap()
                    Text(lift.primary).font(.display(24, .heavy)).textCase(.uppercase).foregroundStyle(Sprint.coral)
                        .lineLimit(2).minimumScaleFactor(0.7)
                    if !lift.secondary.isEmpty, lift.secondary != "nothing else", !lift.steps.isEmpty {
                        Text("Helped by \(lift.secondary)").tSub()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(Space.g4)
            .background(Sprint.s1, in: .rect(cornerRadius: Radius.panel, style: .continuous))
            .accessibilityElement(children: .combine)
            VStack(alignment: .leading, spacing: Space.g3) {
                ForEach(Array(lift.steps.enumerated()), id: \.offset) { i, step in
                    HStack(alignment: .firstTextBaseline, spacing: Space.g3) {
                        Text("\(i + 1)").font(.display(20, .heavy)).foregroundStyle(Sprint.coral).frame(width: 18)
                        Text(step).font(.subheadline)
                    }
                }
            }
            note("Cue.", lift.cue)
            note("Common mistake.", lift.mistake)
        }
        .padding(.top, Space.g2)
    }

    private func note(_ title: String, _ text: String) -> some View {
        Text("\(Text(title).bold().foregroundStyle(.white)) \(text)")
            .font(.subheadline)
            .foregroundStyle(Sprint.muted)
            .padding(Space.g3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
    }
}

/// Where a lift sits against competitive raw lifters at your body weight.
struct StrengthLevelRow: View {
    let lift: String
    let level: SmartSets.Level

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            HStack(alignment: .firstTextBaseline) {
                Text("Strength level").tCap()
                Spacer()
                Text(level.name).font(.display(22, .heavy)).textCase(.uppercase)
            }
            HStack(spacing: 3) {
                ForEach(SmartSets.levels.indices, id: \.self) { i in
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Sprint.s2)
                            Capsule().fill(Sprint.coral)
                                .frame(width: geo.size.width * (i < level.index ? 1 : i == level.index ? level.progress : 0))
                        }
                    }
                    .frame(height: 6)
                }
            }
            Text(level.index == SmartSets.levels.count - 1
                 ? "At the top of the scale for your body weight."
                 : "\(Int((level.progress * 100).rounded()))% of the way to \(level.next). Compared with competitive raw lifters at your body weight.").tSub()
        }
        .panel()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("strengthLevel")
    }
}
