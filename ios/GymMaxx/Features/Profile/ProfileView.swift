import SwiftUI

/// You: streak, calendar, what you're working toward, badges, settings.
/// Opens from the avatar on every tab.
struct ProfileView: View {
    @State private var badge: LiftBadge?
    @AppStorage(CoachVoice.storageKey) private var voice = CoachVoice.plain.rawValue
    @AppStorage("userName") private var name = ""
    @AppStorage("start-bench") private var bench = 205
    @AppStorage("daysPerWeek") private var days = 4
    @State private var store = Store.shared
    @State private var paywall = false
    /// The Year in Iron being shown, built when its card is tapped.
    @State private var yearRecap: YearInIron?
    /// The Year in Iron and Plate Wall zoom open from their cards.
    @Namespace private var zoom
    /// The tab stack's namespace, for the recap pushed through `Route`.
    @Environment(\.zoomNamespace) private var stackZoom

    /// Bench max from your logged sets, else your setup answer, so Profile
    /// and the program quote the same number. nil with neither.
    private var benchNow: Int? {
        if Motion.uiTesting {
            let logged = MainLift.bench.estimated
            return logged > 0 ? logged : Int((Double(bench) * 1.13).rounded())
        }
        return MainLift.bench.known?.value
    }
    /// About 8% over today's bench max, to the next 5 lb.
    private var benchGoal: Int? { benchNow.map { Int((Double($0) * 1.08 / 5).rounded(.up)) * 5 } }

    private var benchLine: String {
        guard let benchNow else { return "" }
        if Motion.uiTesting { return "\(benchNow) now. On pace at 5 lb every 3 weeks." }
        return MainLift.bench.known?.fromLog == true ? "\(benchNow) now, from your logged sets." : "\(benchNow) now, from your setup answer."
    }

    /// When the first workout was logged on this phone.
    private var since: String {
        if Motion.uiTesting { return "Lifting since Oct 2026" }
        guard let first = TrainingLog.logs.map(\.date).min() else { return "No workouts logged yet" }
        return "Logging since \(first.formatted(.dateTime.month(.abbreviated).year()))"
    }

    private var streak: TrainingLog.Summary { TrainingLog.summary() }

    var body: some View {
        let badges = LiftBadge.all
        let plates = PlateWall.current()
        let yearStatus = YearInIron.currentStatus()
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g6) {
                identity
                // December and January, once the year has enough workouts;
                // a quiet line while it doesn't, nothing the rest of the year.
                YearInIronCard(status: yearStatus, zoom: zoom) {
                    if case .ready(let year) = yearStatus { yearRecap = YearInIron.current(year: year) }
                }
                // Only once a whole month you trained in is behind you.
                if let month = MonthRecap.latest { monthlyRecap(month) }

                maxesWall

                NavigationLink {
                    PlateWallView(plates: plates)
                        .zoomDestination(ProfileZoom.plateWall, in: zoom)
                } label: {
                    PlateWallCard(plates: plates)
                        .zoomSource(ProfileZoom.plateWall, in: zoom)
                }
                .pressFeel()
                .accessibilityIdentifier("plateWall")

                VStack(alignment: .leading, spacing: Space.g3) {
                    calendar
                    Label {
                        Text(streak.freezes == 0 ? "Four weeks on target earns a snowflake, which covers a missed week. They're never for sale." : "\(streak.freezes == 1 ? "One snowflake" : "Two snowflakes") saved. A missed week uses one, so the streak keeps going.")
                    } icon: {
                        Image(systemName: "snowflake").foregroundStyle(Sprint.coral)
                    }
                    .tSub()
                }

                VStack(alignment: .leading, spacing: Space.g2) {
                    Caps(text: "Goals")
                    ListCard {
                    if let benchNow, let benchGoal {
                        goal("Bench \(benchGoal)", benchLine, min(1, Double(benchNow) / Double(max(1, benchGoal))), divider: true)
                    }
                    goal("\(days) workouts a week", "\(streak.current?.sessions ?? 0) of \(days) this week.", min(1, Double(streak.current?.sessions ?? 0) / Double(max(1, days))), divider: false)
                    }
                }

                if !store.isPro {
                    Button { paywall = true } label: {
                        // A ticket, not another icon row: the trial length is
                        // the headline, torn off by a dashed seam.
                        HStack(spacing: 0) {
                            VStack(spacing: -2) {
                                Text("\(Store.trialDays)").font(.numeral(46)).foregroundStyle(Sprint.coral)
                                Text("days free").tCap()
                            }
                            .frame(width: 84)
                            Line()
                                .stroke(Sprint.faint, style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                                .frame(width: 1)
                                .padding(.vertical, -Space.g2)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Bruut Pro").font(.display(20, .heavy)).textCase(.uppercase)
                                Text("Adapt picks today's weight from your recovery.").tSub()
                            }
                            .padding(.leading, Space.g4)
                            Spacer(minLength: Space.g2)
                            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
                        }
                        .panel()
                        .overlay(RoundedRectangle(cornerRadius: Radius.panel, style: .continuous).strokeBorder(Sprint.coral.opacity(0.35), lineWidth: 1))
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("Try Bruut Pro free for \(Store.trialDays) days. Adapt picks today's weight from your recovery.")
                    }
                    .pressFeel()
                    .accessibilityIdentifier("profileTryPro")
                }

                VStack(alignment: .leading, spacing: Space.g3) {
                    HStack(alignment: .firstTextBaseline) {
                        Caps(text: "Badges")
                        Spacer()
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text("\(badges.filter { !$0.locked }.count)").font(.numeral(22)).foregroundStyle(Sprint.gold)
                            Text("of \(badges.count) earned").tSub()
                        }
                        .accessibilityElement(children: .combine)
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.g3), count: 3), spacing: Space.g5) {
                        ForEach(badges) { b in
                            Button { badge = b } label: {
                                VStack(spacing: Space.g1) {
                                    LiftMedal(badge: b, size: 64)
                                    Text(b.name).font(.caption.weight(.semibold))
                                        .foregroundStyle(b.locked ? Sprint.muted : .white)
                                        .multilineTextAlignment(.center)
                                        .lineLimit(2)
                                }
                                .frame(maxWidth: .infinity, alignment: .top)
                            }
                            .pressFeel()
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(b.locked ? "\(b.name), locked. \(b.toGo)" : "\(b.name), earned. \(b.earned ?? "")")
                            .accessibilityIdentifier("badge-\(b.id)")
                        }
                    }
                    .padding(.vertical, Space.g4)
                    .padding(.horizontal, Space.g3)
                    .background(Sprint.s1, in: .rect(cornerRadius: Radius.panel, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: Radius.panel, style: .continuous).strokeBorder(Color.white.opacity(0.05), lineWidth: 1) }
                }

                ListCard {
                    NavigationLink { YourNumbersView() } label: {
                        Row {
                            navTitle("Your numbers", "chart.bar.fill")
                        } trailing: {
                            HStack(spacing: Space.g2) {
                                Text("Maintenance, targets, max").tSub()
                                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
                            }
                        }
                    }
                    .pressFeel()
                    .accessibilityIdentifier("yourNumbers")
                    NavigationLink { CoachVoiceView() } label: {
                        Row {
                            navTitle("Coach voice", "waveform")
                        } trailing: {
                            HStack(spacing: Space.g2) {
                                Text(voice).tSub()
                                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
                            }
                        }
                    }
                    .pressFeel()
                    .accessibilityIdentifier("coachVoice")
                    NavigationLink { EquipmentSettingsView() } label: {
                        Row {
                            navTitle("Equipment", "dumbbell.fill")
                        } trailing: {
                            HStack(spacing: Space.g2) {
                                Text("Bar, plates, dumbbells").tSub()
                                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
                            }
                        }
                    }
                    .pressFeel()
                    .accessibilityIdentifier("equipmentSettings")
                    NavigationLink { SettingsView() } label: {
                        Row(divider: false) {
                            navTitle("Settings", "gearshape.fill")
                        } trailing: {
                            HStack(spacing: Space.g2) {
                                Text("Units, rest, alerts, data").tSub()
                                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
                            }
                        }
                    }
                    .pressFeel()
                    .accessibilityIdentifier("openSettings")
                }
            }
            .sprintScreen()
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .bruutBackground()
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .minimizingTopBar()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { SettingsView() } label: { Image(systemName: "gearshape") }
                    .accessibilityLabel("Settings")
            }
        }
        .sheet(item: $badge) { BadgeSheet(badge: $0) }
        .fullScreenCover(item: $yearRecap) { recap in
            YearInIronView(recap: recap)
                .zoomDestination(ProfileZoom.yearInIron, in: zoom)
        }
        .fullScreenCover(isPresented: $paywall) {
            PaywallView(onClose: { paywall = false }, onBought: { paywall = false })
        }
    }

    /// Who you are and what you've done, as one hero: the avatar and name
    /// on top, the lifetime totals in a tray under them.
    private var identity: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let records = TrainingLog.logs.reduce(0) { $0 + $1.records.count }
        return VStack(alignment: .leading, spacing: Space.g4) {
            HStack(spacing: Space.g4) {
                Avatar(size: 64)
                VStack(alignment: .leading, spacing: Space.g1) {
                    Text(name.isEmpty ? "You" : name).font(.display(30, .black)).textCase(.uppercase)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Text(since).tSub()
                }
                Spacer(minLength: 0)
                Text(store.isPro ? "Pro" : "Free")
                    .font(.caption.weight(.bold)).textCase(.uppercase).tracking(0.6)
                    .foregroundStyle(store.isPro ? Sprint.gold : Sprint.muted)
                    .padding(.horizontal, Space.g3).frame(height: 28)
                    .glassEffect(.regular, in: .capsule)
            }
            if TrainingLog.sessionCount > 0 {
                HeroStatTray(stats: [("\(TrainingLog.sessionCount)", "Workouts"),
                                     ("\(streak.streak)", "Week streak"),
                                     ("\(records)", "Records")])
            } else {
                // No zeros in a row: say what fills the tray instead.
                HStack(spacing: Space.g3) {
                    Image(systemName: "figure.strengthtraining.traditional")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Sprint.coral)
                        .frame(width: 34, height: 34)
                        .background(Sprint.coralSoft, in: .circle)
                    Text("Your workouts, streak and records show here after your first session.").tSub()
                    Spacer(minLength: 0)
                }
                .padding(Space.g3)
                .background(Color.white.opacity(0.04), in: .rect(cornerRadius: 14, style: .continuous))
                .accessibilityElement(children: .combine)
            }
        }
        .padding(Space.g4)
        .background { HeroBackground(glow: Sprint.coral, ghost: .plate) }
        .clipShape(shape)
        .overlay { shape.strokeBorder(Color.white.opacity(0.06), lineWidth: 1) }
    }

    /// The latest month's recap as a feature card: its lead number big, how
    /// it moved, and the month's weekly volume as small bars.
    private func monthlyRecap(_ m: MonthRecap) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.panel, style: .continuous)
        let peak = max(1, m.volumeBars.max() ?? 1)
        return NavigationLink(value: Route.monthlyRecap) {
            HStack(alignment: .bottom, spacing: Space.g4) {
                VStack(alignment: .leading, spacing: 2) {
                    Caps(text: "\(m.name) recap", color: Sprint.coral)
                    Text("\(m.heroValue)").font(.numeral(46, .black))
                        .padding(.top, Space.g1)
                    Text("\(m.heroLabel), \(m.heroLine.lowercased())")
                        .font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted).lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: Space.g2) {
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
                    HStack(alignment: .bottom, spacing: 3) {
                        ForEach(m.volumeBars.indices, id: \.self) { i in
                            let last = i == m.volumeBars.count - 1
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .fill(last ? Sprint.coral : Sprint.coral.opacity(0.32))
                                .frame(width: 7, height: 10 + 38 * CGFloat(m.volumeBars[i] / peak))
                        }
                    }
                    .frame(height: 48, alignment: .bottom)
                    .accessibilityHidden(true)
                }
            }
            .padding(Space.g4)
            .background {
                ZStack {
                    Sprint.s1
                }
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(Color.white.opacity(0.05), lineWidth: 1) }
            .contentShape(shape)
            .zoomSource(ZoomID.monthlyRecap, in: stackZoom, cornerRadius: Radius.panel)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Monthly recap, \(m.name). \(m.heroLabel) \(m.heroValue). \(m.heroLine).")
        }
        .pressFeel()
        .accessibilityIdentifier("monthlyRecap")
    }

    /// The four big lifts as a wall: what you'd tell someone who asks
    /// what you bench. Bench shows its goal under it.
    private var maxesWall: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            HStack {
                Text("Estimated maxes").tCap()
                Spacer()
                Text("lb").tCap()
            }
            Grid(horizontalSpacing: Space.g3, verticalSpacing: Space.g3) {
                GridRow { maxTile(.squat); maxTile(.bench) }
                GridRow { maxTile(.deadlift); maxTile(.press) }
            }
        }
    }

    /// A lift's max from your logged sets or your setup answer, or a dash
    /// and how to fill it.
    private func maxTile(_ lift: MainLift) -> some View {
        let value: Int? = Motion.uiTesting ? (lift == .bench ? benchNow : Optional(lift.estimated)) : lift.known?.value
        let fromSetup = !Motion.uiTesting && lift.known?.fromLog == false
        let target = lift == .bench ? benchGoal : nil
        let caption: String
        if value == nil {
            caption = "Log a set to see it"
        } else if let target {
            caption = "Goal \(target)"
        } else {
            caption = fromSetup ? "From setup" : lift.exercise
        }
        return VStack(alignment: .leading, spacing: 2) {
            Text(lift.rawValue).tCap()
            Text(value.map { "\($0)" } ?? "–").font(.numeral(40, .black))
            Text(caption).font(.caption.weight(.medium)).foregroundStyle(target != nil ? Sprint.coral : Sprint.faint)
        }
        .padding(Space.g4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Sprint.s1, in: .rect(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// The last five weeks as a small grid, from the workout log and the
    /// saved sets (WorkoutHeatmapCard). UI test runs show the demo log
    /// TrainingLog seeds, through the same path.
    private var calendar: some View {
        WorkoutHeatmapCard(heatmap: WorkoutHeatmap.make(logs: TrainingLog.logs, sets: LiftHistory.all,
                                                        calendar: TrainingLog.calendar, now: .now))
    }

    /// A row title with its icon in a small tile, like an iOS settings row.
    private func navTitle(_ t: String, _ symbol: String) -> some View {
        HStack(spacing: Space.g3) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Sprint.coral)
                .frame(width: 32, height: 32)
                .background(Sprint.coralSoft, in: .rect(cornerRadius: 9, style: .continuous))
                .accessibilityHidden(true)
            Text(t).tTitle()
        }
    }

    private func goal(_ t: String, _ s: String, _ p: Double, divider: Bool) -> some View {
        VStack(spacing: Space.g2) {
            HStack(alignment: .firstTextBaseline) {
                TitleSub(title: t, sub: s)
                Spacer()
                Text("\(Int((p * 100).rounded()))%").font(.numeral(22))
                    .foregroundStyle(p >= 1 ? Sprint.green : .white)
            }
            Bar(value: p, height: 4)
        }
        .padding(.vertical, Space.g3)
        .overlay(alignment: .bottom) { if divider { Rectangle().fill(Sprint.line).frame(height: 1) } }
        .accessibilityElement(children: .combine)
    }

    private func setting(_ t: String, _ v: String, divider: Bool = true) -> some View {
        Button {} label: {
            Row(divider: divider) {
                Text(t).tTitle()
            } trailing: {
                HStack(spacing: Space.g2) {
                    Text(v).tSub()
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

nonisolated struct Hexagon: Shape {
    nonisolated func path(in r: CGRect) -> Path {
        let w = r.width, h = r.height
        return Path { p in
            p.move(to: CGPoint(x: w * 0.5, y: h * 0.05))
            p.addLine(to: CGPoint(x: w * 0.89, y: h * 0.27))
            p.addLine(to: CGPoint(x: w * 0.89, y: h * 0.73))
            p.addLine(to: CGPoint(x: w * 0.5, y: h * 0.95))
            p.addLine(to: CGPoint(x: w * 0.11, y: h * 0.73))
            p.addLine(to: CGPoint(x: w * 0.11, y: h * 0.27))
            p.closeSubpath()
        }
    }
}

struct BadgeSheet: View {
    let badge: LiftBadge
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = Motion.uiTesting

    /// Gold is for records: only an earned strength badge says it in gold.
    private var capsColor: Color {
        if badge.locked { return Sprint.muted }
        return badge.tone == .gold ? Sprint.gold : Color.white
    }

    var body: some View {
        VStack(spacing: Space.g3) {
            LiftMedal(badge: badge, size: 112, showsProgress: false)
                .scaleEffect(appeared || reduceMotion ? 1 : 0.6)
                .rotationEffect(.degrees(appeared || reduceMotion ? 0 : -40))
                .opacity(appeared ? 1 : 0)
                .padding(.vertical, Space.g4)
            Caps(text: badge.locked ? "Locked" : "Earned · \(badge.earned ?? "")", color: capsColor)
            Text(badge.name).font(.display(32, .heavy)).textCase(.uppercase).multilineTextAlignment(.center)
            if badge.locked { Text(badge.toGo).tSub() }
            Text(badge.rule).font(.subheadline).multilineTextAlignment(.center).frame(maxWidth: 280)
            if badge.locked {
                Bar(value: badge.progress, height: 6).frame(maxWidth: 200)
            }
            Spacer(minLength: 0)
            HStack(spacing: Space.g3) {
                Button("Close") { dismiss() }.buttonStyle(.sprint(.secondary, .medium)).frame(maxWidth: .infinity)
                if !badge.locked {
                    ShareLink(item: "\(badge.name) on Bruut") {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.sprint(.primary, .medium))
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.horizontal, Space.g4)
        .padding(.top, Space.g6)
        .padding(.bottom, Space.g2)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .onAppear {
            // Earned medals land with the record haptic and the celebration
            // spring; locked ones just settle in.
            if !badge.locked && !Motion.uiTesting { Feel.entered() }
            Motion.perform(badge.locked ? Motion.settle : Motion.bounce, reduceMotion: reduceMotion) { appeared = true }
        }
    }
}

/// A lift badge as a flat medal, the same look as the step awards
/// (StepMedal): a rim, a face with its upper half a step lighter, an
/// engraved inner line and the mark. Plate badges are round like a plate,
/// body weight ones a shield, streaks a beaded coin with the flame, the
/// workout counts an octagon. Earned strength badges are gold, since each
/// one is a record; other earned badges are steel; locked ones are neutral
/// grey, with their progress under them. Earned comes from the log only
/// (`LiftBadge.all`). No glow, no gradient.
struct LiftMedal: View {
    let badge: LiftBadge
    var size: CGFloat = 64
    var showsProgress = true

    /// Medal inks beside Sprint's. The gold pair matches StepMedal's.
    private enum Ink {
        static let goldRim = Color(red: 0.80, green: 0.58, blue: 0.17)
        static let goldInk = Color(red: 0.30, green: 0.19, blue: 0.0)
        static let steelFace = Color(white: 0.82)
        static let steelRim = Color(white: 0.52)
        static let steelInk = Color(white: 0.16)
    }

    private var earned: Bool { !badge.locked }
    private var record: Bool { badge.tone == .gold }
    private var rim: Color { earned ? (record ? Ink.goldRim : Ink.steelRim) : Sprint.s3 }
    private var faceColor: Color { earned ? (record ? Sprint.gold : Ink.steelFace) : Sprint.s1 }
    private var ink: Color { earned ? (record ? Ink.goldInk : Ink.steelInk) : Sprint.faint }

    var body: some View {
        VStack(spacing: size * 0.1) {
            medal
                .frame(width: size, height: size)
            if showsProgress && badge.locked {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Sprint.s2)
                        Capsule().fill(Sprint.muted)
                            .frame(width: geo.size.width * max(0, min(1, badge.progress)))
                    }
                }
                .frame(width: size * 0.6, height: 3)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private var medal: some View {
        switch badge.mark {
        case .flame:
            ZStack {
                layers(Circle(), width: size * 0.92, height: size * 0.92, ring: 0.2)
                BeadRingShape(count: 20)
                    .fill(rim.opacity(earned ? 0.85 : 1))
                    .padding(size * 0.075)
                    .frame(width: size * 0.92, height: size * 0.92)
            }
        case .text:
            if badge.id.hasPrefix("bw-") {
                layers(ShieldShape(), width: size * 0.84, height: size * 0.96, ring: 0.15, lift: 0.05)
            } else if record {
                layers(Circle(), width: size * 0.94, height: size * 0.94, ring: 0.2)
            } else {
                layers(OctagonShape(), width: size * 0.94, height: size * 0.94, ring: 0.17)
            }
        }
    }

    /// The layers every medal shares, in `shape`.
    private func layers<S: Shape>(_ shape: S, width: CGFloat, height: CGFloat, ring: CGFloat, lift: CGFloat = 0) -> some View {
        let edge: CGFloat = size * 0.06
        return ZStack {
            shape.fill(rim)
            shape.fill(faceColor).padding(edge)
            if earned {
                // Flat shading: the upper half of the face a step lighter.
                shape.fill(Color.white.opacity(0.16))
                    .padding(edge)
                    .mask {
                        VStack(spacing: 0) {
                            Rectangle()
                            Color.clear
                        }
                    }
            }
            shape.stroke(rim.opacity(earned ? 0.75 : 1), lineWidth: max(1, size * 0.022))
                .padding(size * ring)
            mark
                .frame(width: width * 0.6)
                .offset(y: -size * lift)
        }
        .frame(width: width, height: height)
    }

    @ViewBuilder private var mark: some View {
        switch badge.mark {
        case .text(let t):
            Text(t)
                .font(.system(size: size * (t.count > 3 ? 0.24 : 0.28), weight: .black).width(.condensed).italic())
                .monospacedDigit()
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
        case .flame:
            if earned {
                StreakFlame(state: .lit, size: size * 0.36, tint: ink)
            } else {
                ZStack {
                    FlameShape().stroke(ink, lineWidth: max(1, size * 0.027))
                    FlameShape(inner: true).stroke(ink, lineWidth: max(1, size * 0.027))
                }
                .frame(width: size * 0.36, height: size * 0.36)
            }
        }
    }
}

/// Zoom ids for the screens Profile opens from its own cards.
enum ProfileZoom {
    static let plateWall = "zoom.plateWall"
    static let yearInIron = "zoom.yearInIron"
}

/// Plain or Raw, with the same five moments in each voice.
struct CoachVoiceView: View {
    @AppStorage(CoachVoice.storageKey) private var voice = CoachVoice.plain.rawValue
    @AppStorage("coachVoiceNotifications") private var rawNotifications = false

    private var current: CoachVoice { CoachVoice(rawValue: voice) ?? .plain }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g5) {
                VStack(alignment: .leading, spacing: 2) {
                    Caps(text: "How Bruut talks to you", color: Sprint.coral)
                    Text("Coach voice").tXL()
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)

                HStack(spacing: Space.g3) {
                    ForEach(CoachVoice.allCases) { v in voiceCard(v) }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("voicePicker")

                VStack(alignment: .leading, spacing: Space.g2) {
                    Caps(text: "What you'll hear").accessibilityAddTraits(.isHeader)
                    ListCard {
                        ForEach(Array(CoachVoice.samples(current).enumerated()), id: \.offset) { i, m in
                            VStack(alignment: .leading, spacing: 4) {
                                Caps(text: m.0)
                                if current == .raw {
                                    Text(m.1).font(.display(20, .heavy)).textCase(.uppercase)
                                } else {
                                    Text(m.1).font(.subheadline.weight(.semibold))
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, Space.g3)
                            .overlay(alignment: .bottom) { if i < 4 { Rectangle().fill(Sprint.line).frame(height: 1) } }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .animation(Motion.glide, value: voice)
                }

                ListCard {
                    Toggle(isOn: $rawNotifications) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Raw in notifications").tTitle()
                            Text(current == .plain ? "Pick Raw first" : "Off keeps your lock screen plain").tSub()
                        }
                    }
                    .tint(Sprint.coral)
                    .disabled(current == .plain)
                    .padding(.vertical, Space.g3)
                }
                Label("Nothing Raw ever goes on a share card.", systemImage: "square.and.arrow.up")
                    .font(.caption).foregroundStyle(Sprint.faint)
            }
            .sprintScreen()
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
    }
}


extension CoachVoiceView {
    /// A whole card per voice, with one line in that voice, so you pick by hearing it.
    fileprivate func voiceCard(_ v: CoachVoice) -> some View {
        let on = current == v
        let line = CoachVoice.samples(v).first?.1 ?? ""
        return Button {
            guard !on else { return }
            withAnimation(Motion.settle) { voice = v.rawValue }
            Feel.selection()
        } label: {
            VStack(alignment: .leading, spacing: Space.g3) {
                HStack {
                    Text(v.rawValue).font(.display(26, .heavy)).textCase(.uppercase)
                        .foregroundStyle(on ? .white : Sprint.muted)
                    Spacer(minLength: 0)
                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(on ? Sprint.coral : Sprint.faint)
                        .contentTransition(.symbolEffect(.replace))
                }
                Text(v == .raw ? line.uppercased() : line)
                    .font(v == .raw ? .display(15, .heavy) : .footnote.weight(.semibold))
                    .foregroundStyle(on ? .white : Sprint.muted)
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Caps(text: v == .raw ? "Jokes, never at you" : "Just what's next", color: on ? Sprint.coral : Sprint.faint)
            }
            .padding(Space.g4)
            .frame(maxWidth: .infinity, minHeight: 172, alignment: .topLeading)
            .background {
                ZStack {
                    Sprint.s1
                }
            }
            .clipShape(.rect(cornerRadius: Radius.panel, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.panel, style: .continuous)
                    .strokeBorder(on ? Sprint.coral : Color.white.opacity(0.06), lineWidth: on ? 1.5 : 1)
            }
            .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("voice-\(v.rawValue)")
    }
}

/// A vertical line through the middle of its frame, for the ticket seam.
nonisolated private struct Line: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path(); p.move(to: CGPoint(x: rect.midX, y: rect.minY)); p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY)); return p
    }
}
