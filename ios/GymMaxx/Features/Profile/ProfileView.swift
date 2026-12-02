import SwiftUI

/// You: who you are, how consistent you've been, how strong you are, what
/// you've earned, then the tools. Opens from the avatar on every tab.
///
/// The order follows what people open a profile for (see the profile
/// research): identity and three headline numbers first, the last five
/// weeks right under them, then strength, records, badges and recaps, and
/// one way into Settings at the end. Every card is in the board kit, and
/// every number is from this phone's log (the demo's under -uiTesting).
struct ProfileView: View {
    @State private var badge: LiftBadge?
    @AppStorage(CoachVoice.storageKey) private var voice = CoachVoice.plain.rawValue
    @AppStorage("userName") private var name = ""
    @State private var store = Store.shared
    @State private var paywall = false
    @State private var editing = false
    /// The Year in Iron being shown, built when its card is tapped.
    @State private var yearRecap: YearInIron?
    /// The Year in Iron and Plate Wall zoom open from their cards.
    @Namespace private var zoom
    /// The tab stack's namespace, for the recap pushed through `Route`.
    @Environment(\.zoomNamespace) private var stackZoom

    var body: some View {
        let logs = TrainingLog.logs
        let summary = TrainingLog.summary()
        let plates = PlateWall.current()
        let yearStatus = YearInIron.currentStatus()
        let badges = LiftBadge.all
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                ProfileHeader(name: name, since: since(logs),
                              stats: headerStats(logs: logs, plates: plates, summary: summary)) {
                    editing = true
                }

                consistency(summary, trained: !logs.isEmpty)

                MaxesBoard(tiles: MaxTileModel.current())

                NavigationLink {
                    PlateWallView(plates: plates)
                        .zoomDestination(ProfileZoom.plateWall, in: zoom)
                } label: {
                    ProfileRecordsBoard(plates: plates)
                        .zoomSource(ProfileZoom.plateWall, in: zoom)
                }
                .pressFeel()
                .accessibilityIdentifier("plateWall")

                BadgeRow(badges: badges) { badge = $0 }

                // Only once a whole month you trained in is behind you.
                if let month = MonthRecap.latest {
                    NavigationLink(value: Route.monthlyRecap) {
                        MonthRecapBoard(month: month)
                            .zoomSource(ZoomID.monthlyRecap, in: stackZoom, cornerRadius: Radius.card)
                    }
                    .pressFeel()
                    .accessibilityIdentifier("monthlyRecap")
                }
                // December and January, once the year has enough workouts;
                // a quiet line while it doesn't, nothing the rest of the year.
                YearInIronCard(status: yearStatus, zoom: zoom) {
                    if case .ready(let year) = yearStatus { yearRecap = YearInIron.current(year: year) }
                }

                tools
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .bruutBackground()
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .minimizingTopBar()
        .sheet(item: $badge) { BadgeDetailSheet(info: $0.info) }
        // A badge newly earned from the log lands here once (BadgeInbox).
        .badgeMoments(badges.map(\.info))
        .sheet(isPresented: $editing) { EditProfileSheet() }
        .fullScreenCover(item: $yearRecap) { recap in
            YearInIronView(recap: recap)
                .zoomDestination(ProfileZoom.yearInIron, in: zoom)
        }
        .fullScreenCover(isPresented: $paywall) {
            PaywallView(onClose: { paywall = false }, onBought: { paywall = false })
        }
    }

    // MARK: Header

    /// "Lifting since Oct 2026", from the first workout logged; nil before it.
    private func since(_ logs: [WorkoutLog]) -> String? {
        logs.map(\.date).min().map { "Lifting since \($0.formatted(.dateTime.month(.abbreviated).year()))" }
    }

    /// Workouts, records and the weekly streak. Records are the Plate
    /// Wall's plates, so the header, the wall and its card always agree.
    /// Empty before the first workout, so the header says what will fill it.
    private func headerStats(logs: [WorkoutLog], plates: [RecordPlate], summary: TrainingLog.Summary) -> [ProfileStat] {
        guard !logs.isEmpty else { return [] }
        let cal = TrainingLog.calendar
        let monthStart = cal.dateInterval(of: .month, for: .now)?.start ?? .now
        let thisMonth = logs.filter { $0.date >= monthStart }.count
        let week = summary.current
        let met = week.map { ($0.sessions >= $0.target) } ?? false
        let latest = plates.first.map { "Latest \($0.date.formatted(.dateTime.month(.abbreviated).day()))" }
        var weekLine: String? = nil
        var weekSpoken = ""
        if let week {
            weekLine = met ? "\(week.sessions) of \(week.target) · on target" : "\(week.sessions) of \(week.target) this week"
            weekSpoken = " \(week.sessions) of \(week.target) workouts this week."
        }
        return [
            ProfileStat(id: "workouts", value: "\(logs.count)", label: logs.count == 1 ? "Workout" : "Workouts",
                        sub: (thisMonth > 0) ? "\(thisMonth) this month" : nil),
            ProfileStat(id: "records", value: "\(plates.count)", label: plates.count == 1 ? "Record" : "Records",
                        sub: latest ?? "None yet", tone: plates.isEmpty ? .plain : .gold, plate: true),
            ProfileStat(id: "streak", value: "\(summary.streak)", label: "Week streak", sub: weekLine,
                        tone: met ? .green : .plain,
                        spoken: "\(summary.streak) week streak.\(weekSpoken)"),
        ]
    }

    // MARK: Consistency

    /// The last five weeks (WorkoutHeatmapCard, from the workout log and
    /// the saved sets), and what the snowflakes are doing for the streak.
    private func consistency(_ summary: TrainingLog.Summary, trained: Bool) -> some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            WorkoutHeatmapCard(heatmap: WorkoutHeatmap.make(logs: TrainingLog.logs, sets: LiftHistory.all,
                                                            calendar: TrainingLog.calendar, now: .now))
            if trained {
                Label {
                    Text(summary.freezes == 0
                         ? "Four weeks on target earns a snowflake, which covers a missed week. They're never for sale."
                         : "\(summary.freezes == 1 ? "One snowflake" : "Two snowflakes") saved. A missed week uses one, so the streak keeps going.")
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "snowflake").foregroundStyle(Sprint.muted)
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(Sprint.faint)
                .padding(.horizontal, Space.g1)
            }
        }
    }

    // MARK: Tools

    /// Pro (until you have it), the calculators, the coach's voice, your
    /// gear and Settings: the one way into Settings from Profile.
    private var tools: some View {
        VStack(spacing: 0) {
            if !store.isPro {
                Button { paywall = true } label: {
                    ToolRow(title: "Bruut Pro", symbol: "bolt.fill", value: "\(Store.trialDays) days free")
                }
                .pressFeel()
                .accessibilityLabel("Try Bruut Pro free for \(Store.trialDays) days. Adapt picks today's weight from your recovery.")
                .accessibilityIdentifier("profileTryPro")
            }
            NavigationLink { YourNumbersView() } label: {
                ToolRow(title: "Your numbers", symbol: "chart.bar.fill", value: "Calories, maxes")
            }
            .pressFeel()
            .accessibilityIdentifier("yourNumbers")
            NavigationLink { CoachVoiceView() } label: {
                ToolRow(title: "Coach voice", symbol: "waveform", value: voice)
            }
            .pressFeel()
            .accessibilityIdentifier("coachVoice")
            NavigationLink { EquipmentSettingsView() } label: {
                ToolRow(title: "Equipment", symbol: "dumbbell.fill", value: "Bar and plates")
            }
            .pressFeel()
            .accessibilityIdentifier("equipmentSettings")
            NavigationLink { SettingsView() } label: {
                ToolRow(title: "Settings", symbol: "gearshape.fill", value: "Units, alerts, data", divider: false)
            }
            .pressFeel()
            .accessibilityIdentifier("openSettings")
        }
        .boardCard()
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
