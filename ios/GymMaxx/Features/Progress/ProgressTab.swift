import SwiftUI

/// Progress, a main tab: how consistent you've been, how strong you are,
/// and the doors to your history, records, badges and muscles. It wears
/// the day's wash like Home and Train (design/bruut-ahead/DESIGN.md,
/// "Progress"). Phase 1 of the redesign: the hero, the stats and the doors
/// are new; the boards under them are the ones that used to live on
/// Profile. Every number is from this phone's log (the demo's under
/// -uiTesting).
struct ProgressTab: View {
    @Binding var path: NavigationPath
    @Environment(WorkoutSession.self) private var session
    @State private var badge: LiftBadge?
    /// The Year in Iron being shown, built when its card is tapped.
    @State private var yearRecap: YearInIron?
    /// Bumped by pull to refresh, so the log-based boards are read again.
    @State private var reloads = 0
    /// The Year in Iron and Plate Wall zoom open from their cards.
    @Namespace private var zoom
    /// The tab stack's namespace, for the screens pushed through `Route`.
    @Environment(\.zoomNamespace) private var stackZoom

    var body: some View {
        let _ = reloads
        let logs = TrainingLog.logs
        let summary = TrainingLog.summary()
        let plates = PlateWall.current()
        let yearStatus = YearInIron.currentStatus()
        let badges = LiftBadge.all
        let rest = DayKind.isRest
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g4) {
                DayHeader(title: "Progress")

                ProgressHero(summary: summary)

                stats(logs: logs, plates: plates)

                doors(logs: logs, plates: plates, badges: badges)

                consistency(summary, trained: !logs.isEmpty)

                MaxesBoard(tiles: MaxTileModel.current())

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
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .bruutRefresh {
            await Recovery.shared.refresh()
            reloads += 1
        }
        .dayWash(rest: rest)
        .bruutBackground()
        .statusFade(DayKind.top(rest: rest))
        .sheet(item: $badge) { BadgeDetailSheet(info: $0.info) }
        // A badge newly earned from the log lands here once (BadgeInbox).
        .badgeMoments(badges.map(\.info))
        .fullScreenCover(item: $yearRecap) { recap in
            YearInIronView(recap: recap)
                .zoomDestination(ProfileZoom.yearInIron, in: zoom)
        }
    }

    // MARK: Stats

    /// "44 workouts · 9 records · 3 this month", Home's stats row: numbers
    /// in the numeral face, words grey, records gold.
    private func stats(logs: [WorkoutLog], plates: [RecordPlate]) -> some View {
        let cal = TrainingLog.calendar
        let month = logs.filter { cal.isDate($0.date, equalTo: .now, toGranularity: .month) }.count
        return HStack(alignment: .firstTextBaseline, spacing: Space.g5) {
            ProgressStat(value: "\(logs.count)", word: logs.count == 1 ? "workout" : "workouts")
            ProgressStat(value: "\(plates.count)", word: plates.count == 1 ? "record" : "records", gold: !plates.isEmpty)
            ProgressStat(value: "\(month)", word: "this month")
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("progressStats")
    }

    // MARK: Doors

    /// Calendar, Records, Badges and Muscles, each with its real number.
    /// Train used to carry History, Records and Muscles; they live here now.
    private func doors(logs: [WorkoutLog], plates: [RecordPlate], badges: [LiftBadge]) -> some View {
        let cal = TrainingLog.calendar
        let month = logs.filter { cal.isDate($0.date, equalTo: .now, toGranularity: .month) }.count
        let sets = MuscleActivity.summary(of: MuscleActivity.loggedSets(session: session)).hardSets
        let earned = badges.filter { !$0.locked }.count
        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                NavigationLink(value: CalendarLink()) {
                    QuickTile(tag: "Calendar", icon: "calendar", value: "\(month)", label: "this month")
                }
                .pressFeel()
                .accessibilityIdentifier("progressCalendar")

                NavigationLink {
                    PlateWallView(plates: plates)
                        .zoomDestination(ProfileZoom.plateWall, in: zoom)
                } label: {
                    QuickTile(tag: "Records", icon: "trophy.fill", value: "\(plates.count)",
                              label: plates.count == 1 ? "record" : "records", gold: !plates.isEmpty)
                        .zoomSource(ProfileZoom.plateWall, in: zoom)
                }
                .pressFeel()
                .accessibilityIdentifier("plateWall")
            }
            HStack(spacing: 10) {
                NavigationLink { BadgesView() } label: {
                    QuickTile(tag: "Badges", icon: "medal.fill", value: "\(earned)", label: "of \(badges.count)")
                }
                .pressFeel()
                .accessibilityIdentifier("progressBadges")

                NavigationLink(value: Route.muscles) {
                    QuickTile(tag: "Muscles", icon: "figure.arms.open", value: "\(sets)", label: "sets · 7 days")
                        .zoomSource(ZoomID.muscles, in: stackZoom, cornerRadius: Radius.card)
                }
                .pressFeel()
                .accessibilityIdentifier("progressMuscles")
            }
        }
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
}

/// The streak as the tab's hero: the number huge, "weeks" beside it and
/// "on target" under the noun (white after a small green tick disc, since
/// it sits on the wash), then the week's maths in one sentence.
private struct ProgressHero: View {
    let summary: TrainingLog.Summary

    var body: some View {
        let streak = summary.streak
        let week = summary.current
        let done = week?.sessions ?? 0
        let target = week?.target ?? TrainingLog.target
        VStack(alignment: .leading, spacing: Space.g2) {
            HStack(alignment: .center, spacing: Space.g3) {
                Text("\(streak)")
                    .font(.numeralHero)
                    .foregroundStyle(Color.white)
                    .contentTransition(.numericText())
                VStack(alignment: .leading, spacing: 2) {
                    Text(streak == 1 ? "week" : "weeks")
                        .font(.displaySection)
                        .foregroundStyle(Color.white)
                    HStack(spacing: 6) {
                        if streak > 0 {
                            Image(systemName: "checkmark")
                                .font(.caption2.weight(.heavy))
                                .foregroundStyle(BoardPalette.greenInk)
                                .frame(width: 16, height: 16)
                                .background(Sprint.green, in: .circle)
                        }
                        Text(streak > 0 ? "on target" : "streak")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color.white)
                    }
                }
            }
            Text(Voice.week(done: done, target: target))
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.white.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("progressHero")
    }
}

/// One stat in a row: the number in the numeral face, its word grey.
private struct ProgressStat: View {
    let value: String
    let word: String
    var gold = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value)
                .font(.numeralStat)
                .foregroundStyle(gold ? Sprint.gold : Color.white)
            Text(word)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Sprint.muted)
                .lineLimit(1)
        }
    }
}
