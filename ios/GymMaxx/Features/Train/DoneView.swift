import SwiftUI

/// The finish receipt (build 29): a short, positive page. "Workout 59" and
/// the week; the record as the one hero card, only with a record that
/// stands; three numbers with no labels; "Up on last time", listing only
/// the lifts that went up; skipped lifts as one quiet line; then Share and
/// a wide Done at the foot. Gold only for a record set today, emerald only
/// for done, no red. Notes, the muscle map, next weights and badges live
/// elsewhere (the workout page, the logger). Share and the workout page
/// are full pages with back, on the receipt's own stack.
struct DoneView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Share and the workout page. The walk's `-screen share` stop opens
    /// Share from the first frame.
    @State private var path: [DoneRoute] = ScreenStage.screen == "share" ? [.share] : []
    @State private var copied = false
    /// The summary worked out when the workout was finished
    /// (`WorkoutSession.doneSummary`), kept the first time the screen shows,
    /// so closing it (which loads the next plan into the session) can't
    /// change what's on screen while it goes.
    @State private var kept: DoneSummary?
    /// The entrance runs once, not again when Share closes.
    @State private var entered = false
    /// The motion beats (notes §2): the numbers roll from 0, the plate
    /// falls and lands, the set rolls from the old best, the Up rows rise.
    /// UI tests start where it all lands.
    @State private var rolled = Motion.uiTesting
    @State private var plateDown = Motion.uiTesting
    @State private var landed = Motion.uiTesting
    @State private var upsShown = Motion.uiTesting
    @State private var discsFilled = Motion.uiTesting ? 6 : 0
    /// The SE's sizes: the plate at 104, the numbers at 28.
    @State private var compact = false

    /// The small iPhone at the accessibility sizes: one key docks, not two,
    /// and the big words give up the font's own space, so the workout's
    /// numbers are on the first screen.
    private var tight: Bool { compact && typeSize.isAccessibilitySize }

    /// At the accessibility sizes the numbers come straight after the lead,
    /// over the record and the week, so all three are above the keys.
    private var numbersFirst: Bool { typeSize.isAccessibilitySize }

    /// Badges are out for now (owner's call): they're still awarded and
    /// stored with the workout, but the receipt neither lists them nor plays
    /// their earn moment.
    static let showsBadges = false

    private var current: DoneSummary {
        kept ?? session.doneSummary ?? DoneSummary.make(session: session)
    }

    var body: some View {
        let k = ScreenStage.timed("done summary") { current }
        NavigationStack(path: $path) {
            receipt(k)
                .toolbarVisibility(.hidden, for: .navigationBar)
                .navigationDestination(for: DoneRoute.self) { route in
                    switch route {
                    case .share:
                        ShareCardView(workout: k.story)
                    case .workout:
                        if let w = k.calendarWorkout() {
                            WorkoutDetailView(workout: w)
                        }
                    }
                }
        }
        .onGeometryChange(for: Bool.self) { $0.size.height < 700 } action: { compact = $0 }
        .onAppear {
            ScreenStage.coverUp = true
            if kept == nil { kept = k }
            ScreenStage.ready("done")
        }
        .task {
            guard !session.hasStoppedWork else { return }
            await enter(k)
            // Badges hidden: still record what was earned, as the moment
            // would have, so nothing is lost when they come back.
            if !Self.showsBadges && !Motion.uiTesting { BadgeInbox.shared.sync(k.allBadges) }
        }
    }

    // MARK: The page

    private func receipt(_ k: DoneSummary) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if session.planWriteFailed {
                    Text("Your workout was saved. Your plan for next time couldn’t be updated.")
                        .font(BruutFont.text(14, .medium, typeSize)).foregroundStyle(BruutColor.grey2)
                        .padding(.bottom, 12)
                }
                if session.hasStoppedWork {
                    stopped(k)
                } else {
                    lead(k)
                    if numbersFirst {
                        numbers(k)
                            .padding(.top, tight ? 12 : 18)
                        recordCard(k)
                        weekWords(k)
                            .padding(.top, 22)
                        week(k)
                            .padding(.top, 12)
                    } else {
                        recordCard(k)
                        numbers(k)
                            .padding(.top, k.receipt.gold ? 18 : 22)
                    }
                    if session.programAdvancePending {
                        StateHeadline(kind: .caution, title: "Program day unconfirmed",
                                      line: "Your workout is saved. Reopen Bruut before starting another workout.",
                                      size: .compact) {
                            cautionMark
                        }
                        .padding(.top, 14)
                        .accessibilityIdentifier("doneProgramPending")
                    }
                    if k.receipt.firstEver {
                        firstEver(k)
                    } else {
                        ups(k)
                    }
                    if k.receipt.skipped > 0 { skippedLine(k) }
                    if tight, !session.hasStoppedWork { shareButton.padding(.top, 20) }
                }
                if session.healthSave == .failed {
                    notSavedCard.padding(.top, 18)
                }
            }
            .padding(.horizontal, compact ? 16 : 20)
            // `tight` takes the font's own space off the title, so the page
            // gives it back: the letters start 21 under the status bar.
            .padding(.top, tight ? 23 : compact ? 12 : 20)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        // Share and Done docked at the foot, over the page's own fade.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            actions
                .padding(.horizontal, compact ? 16 : 20)
                .padding(.top, 10)
                .padding(.bottom, compact ? 6 : 12)
                // Solid from the keys' own top edge: the keys are
                // translucent, so nothing may scroll behind them. The fade
                // hangs above it (as `TrnPage`'s foot does).
                .background(BruutColor.page.ignoresSafeArea(edges: .bottom))
                .overlay(alignment: .top) {
                    LinearGradient(colors: [BruutColor.page.opacity(0), BruutColor.page], startPoint: .top, endPoint: .bottom)
                        .frame(height: 28)
                        .offset(y: -28)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
        }
        .background(BruutColor.page.ignoresSafeArea())
    }

    /// A workout ended early from the logger: saved, with its count.
    private func stopped(_ k: DoneSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Workout saved")
                .font(BruutFont.wide(compact ? 30 : 34, typeSize))
                .foregroundStyle(BruutColor.text)
            Text("\(k.summary.setsText) · \(k.summary.liftsText)")
                .font(BruutFont.text(16, .medium, typeSize))
                .foregroundStyle(BruutColor.grey1)
            if session.programAdvancePending {
                Text("Program day unconfirmed. Reopen Bruut to check your plan.")
                    .font(BruutFont.text(14, .medium, typeSize))
                    .foregroundStyle(BruutColor.grey2)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("doneStopped")
    }

    // MARK: Lead

    /// "Workout 59", "Push Day · Sun, Dec 6", the run of weeks and the
    /// week's count, then the week as Home and Train draw it. At the
    /// accessibility sizes the week, its words with it, comes after the
    /// numbers and the record.
    private func lead(_ k: DoneSummary) -> some View {
        let s = k.summary
        let r = k.receipt
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: tight ? 8 : 4) {
                Text.tight("Workout \(r.number)", compact ? -1.6 : -2.2)
                    .font(BruutFont.wide(compact ? 38 : 46, typeSize))
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .modifier(DoneTight(on: tight, size: 38))
                Text("\(name(s)) · \(Day.header(s.finished))")
                    .font(BruutFont.text(16, .medium, typeSize))
                    .foregroundStyle(BruutColor.grey1)
                    .lineLimit(2)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenSummary(k))
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("doneHeader")
            if !numbersFirst {
                weekWords(k)
                    .padding(.top, tight ? 12 : compact ? 16 : 22)
                week(k)
                    .padding(.top, 12)
            }
        }
    }

    /// The run of weeks and the week's count, always right over the week.
    private func weekWords(_ k: DoneSummary) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                streakText(k.receipt, k)
                Spacer(minLength: 8)
                weekText(k)
            }
            VStack(alignment: .leading, spacing: 2) {
                streakText(k.receipt, k)
                weekText(k)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("doneStreak")
    }

    /// The week as Home and Train draw it, to look at: no day opens here.
    private func week(_ k: DoneSummary) -> some View {
        TrnDayStrip(days: k.weekDays.map { $0.row(medal: k.receipt.gold && landed) }, selected: -1,
                    m: compact ? .compact : .phone, behind: BruutColor.page, select: nil)
    }

    private func streakText(_ r: DoneReceipt, _ k: DoneSummary) -> some View {
        Text(DoneReceipt.streakLine(streak: k.week.streak, firstEver: r.firstEver))
            .font(BruutFont.text(16, .semibold, typeSize))
            .foregroundStyle(BruutColor.text)
    }

    private func weekText(_ k: DoneSummary) -> some View {
        Text("\(k.weekDone) of \(k.weekTarget) this week")
            .font(BruutFont.text(15, .regular, typeSize))
            .foregroundStyle(BruutColor.grey2)
            .monospacedDigit()
    }

    // MARK: Record

    @ViewBuilder
    private func recordCard(_ k: DoneSummary) -> some View {
        if k.receipt.gold, let plate = k.report.plate {
            record(plate, others: k.report.otherRecords)
                .padding(.top, tight ? 12 : 18)
        }
    }

    /// The one hero card: the gold plate (it falls onto its spot and is
    /// caught), "New record", the lift and the set in gold rolling from the
    /// old best; other records from today as rows inside the same card.
    private func record(_ plate: CompletionReport.RecordRow, others: [CompletionReport.RecordRow]) -> some View {
        let side: CGFloat = compact ? 104 : 132
        return VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 14) {
                TiltPlate {
                    GoldPlateView(title: HomeLiftName.shown(plate.lift), detail: Self.bare(plate.set))
                }
                .frame(width: side, height: side)
                .offset(y: plateDown ? 0 : -36)
                .opacity(plateDown ? 1 : 0)
                VStack(alignment: .leading, spacing: 3) {
                    Text("New record")
                        .font(BruutFont.text(14, .semibold, typeSize))
                        .foregroundStyle(BruutColor.gold)
                    Text(HomeLiftName.shown(plate.lift))
                        .font(BruutFont.text(16, .semibold, typeSize))
                        .foregroundStyle(BruutColor.text)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    Text(landed ? Self.bare(plate.set) : Self.bare(Self.old(plate.was) ?? plate.set))
                        .font(BruutFont.wide(compact ? 28 : 34, typeSize))
                        .foregroundStyle(BruutColor.gold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .contentTransition(.numericText())
                        .modifier(DoneTight(on: tight, size: 28))
                        .padding(.vertical, tight ? 4 : 0)
                    Text(plate.was + (Self.eachHand(plate.set) ? " · each hand" : ""))
                        .font(BruutFont.text(14, .regular, typeSize))
                        .foregroundStyle(BruutColor.grey2)
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("New record: \(HomeLiftName.shown(plate.lift)), \(plate.set). \(plate.line)")
            .accessibilityIdentifier("donePlate")
            ForEach(Array(others.enumerated()), id: \.offset) { i, r in
                otherRecord(r)
                    .accessibilityIdentifier("doneRecordRow-\(i)")
            }
        }
        .padding(EdgeInsets(top: tight ? 12 : 18, leading: compact ? 14 : 18,
                            bottom: !others.isEmpty ? 10 : tight ? 12 : 18, trailing: compact ? 14 : 18))
        .frame(maxWidth: .infinity, alignment: .leading)
        .bruutHero()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doneRecord")
    }

    /// Another record from today, inside the record card: the medal, the
    /// lift and the set in gold, over a hairline.
    private func otherRecord(_ r: CompletionReport.RecordRow) -> some View {
        HStack(spacing: 10) {
            BruutMedal(size: 16)
            Text(HomeLiftName.shown(r.lift))
                .font(BruutFont.text(15, .semibold, typeSize))
                .foregroundStyle(BruutColor.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            if Self.eachHand(r.set) {
                Text("each hand")
                    .font(BruutFont.text(13, .medium, typeSize))
                    .foregroundStyle(BruutColor.grey2)
                    .lineLimit(1)
            }
            Text(Self.bare(r.set))
                .font(BruutFont.wide(15, typeSize))
                .foregroundStyle(BruutColor.gold)
                .lineLimit(1)
                .fixedSize()
        }
        .frame(minHeight: 44)
        .overlay(alignment: .top) { Rectangle().fill(BruutColor.hair).frame(height: 1) }
        .padding(.top, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Record: \(HomeLiftName.shown(r.lift)), \(r.set). \(r.line)")
    }

    /// "250 × 6" from "250 lb × 6": the unit is said once, by the page.
    static func bare(_ set: String) -> String {
        set.replacingOccurrences(of: " each hand ×", with: " ×")
            .replacingOccurrences(of: " lb ×", with: " ×")
            .replacingOccurrences(of: " kg ×", with: " ×")
    }

    /// The set is a weight in each hand, which `bare` leaves to the line
    /// beside the number.
    static func eachHand(_ set: String) -> Bool { set.contains(" each hand ×") }

    /// "245 × 1" from "was 245 × 1"; nil when the record's "was" isn't a set.
    static func old(_ was: String) -> String? {
        guard was.hasPrefix("was "), was.contains("×") else { return nil }
        return String(was.dropFirst(4))
    }

    // MARK: Numbers

    /// "58 min", "18 sets", "17,105 lb": three numbers, no labels, rolling
    /// up from 0 together as the page arrives. All three are one size: the
    /// largest that fits the row. At the accessibility sizes the weight has
    /// a line of its own under the other two, or all three have, the unit on
    /// the left.
    private func numbers(_ k: DoneSummary) -> some View {
        let s = k.summary
        let minutes = max(0, Int((s.duration / 60).rounded()))
        let volume = Units.whole(s.volume)
        let list: [Stat] = [Stat(value: minutes, unit: "min"),
                            Stat(value: s.sets, unit: s.sets == 1 ? "set" : "sets"),
                            Stat(value: volume, unit: Units.current.symbol)]
        return Group {
            if typeSize.isAccessibilitySize {
                ViewThatFits(in: .horizontal) {
                    VStack(alignment: .leading, spacing: tight ? 6 : 10) {
                        HStack(alignment: .firstTextBaseline, spacing: 16) {
                            largeStat(list[0])
                            Spacer(minLength: 0)
                            largeStat(list[1])
                        }
                        largeStat(list[2])
                    }
                    VStack(spacing: tight ? 6 : 10) {
                        ForEach(list, id: \.unit) { stat in
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                unit(stat)
                                Spacer(minLength: 0)
                                figure(stat, size: 28)
                                    .minimumScaleFactor(0.6)
                                    .modifier(DoneTight(on: tight, size: 28))
                            }
                        }
                    }
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    numbersRow(list, size: compact ? 28 : 34)
                    numbersRow(list, size: compact ? 24 : 28)
                    numbersRow(list, size: compact ? 20 : 24)
                    numbersRow(list, size: 18)
                }
            }
        }
        .padding(.vertical, tight ? 12 : 18)
        .overlay(alignment: .top) { Rectangle().fill(BruutColor.hair).frame(height: 1) }
        .overlay(alignment: .bottom) { Rectangle().fill(BruutColor.hair).frame(height: 1) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(minutes) minutes, \(s.setsText), \(Units.total(s.volume)) \(Units.current.spoken) lifted")
        .accessibilityIdentifier("doneProgress")
    }

    /// One of the receipt's three numbers.
    private struct Stat {
        let value: Int
        let unit: String
    }

    /// A number and its unit at the accessibility sizes.
    private func largeStat(_ stat: Stat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            figure(stat, size: 28)
                .modifier(DoneTight(on: tight, size: 28))
            unit(stat)
        }
    }

    private func numbersRow(_ list: [Stat], size: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            ForEach(Array(list.enumerated()), id: \.offset) { i, stat in
                if i > 0 { Spacer(minLength: 4) }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    figure(stat, size: size)
                    unit(stat)
                }
            }
        }
    }

    /// The number, rolling up from 0 in the room its last value takes, so
    /// the row neither shifts nor changes size on the way.
    private func figure(_ stat: Stat, size: CGFloat) -> some View {
        let shown = rolled ? stat.value : 0
        let font = BruutFont.wide(size, typeSize)
        return Text(stat.value.grouped)
            .font(font)
            .monospacedDigit()
            .lineLimit(1)
            .hidden()
            .overlay(alignment: .trailing) {
                Text(shown.grouped)
                    .font(font)
                    .foregroundStyle(BruutColor.text)
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(shown)))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
    }

    private func unit(_ stat: Stat) -> some View {
        Text(stat.unit)
            .font(BruutFont.text(15, .medium, typeSize))
            .foregroundStyle(BruutColor.grey2)
            .lineLimit(1)
    }

    // MARK: Up on last time

    /// Only the lifts that went up, with what they were; the total's rise
    /// under them, only when it rose. Nothing when nothing went up.
    @ViewBuilder
    private func ups(_ k: DoneSummary) -> some View {
        let r = k.receipt
        if !r.ups.isEmpty || r.totalUp != nil {
            VStack(alignment: .leading, spacing: 0) {
                if !r.ups.isEmpty {
                    Text("Up on last time")
                        .font(BruutFont.text(15, .semibold, typeSize))
                        .foregroundStyle(BruutColor.grey1)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.bottom, 4)
                    ForEach(Array(r.ups.enumerated()), id: \.element.id) { i, up in
                        upRow(up, divider: i < r.ups.count - 1)
                            .opacity(upsShown ? 1 : 0)
                            .offset(y: upsShown || reduceMotion ? 0 : 8)
                            .animation(reduceMotion ? Motion.fade : Motion.settle.delay(Double(i) * Motion.stagger), value: upsShown)
                            .accessibilityIdentifier("doneLift-\(i)")
                    }
                }
                if let total = r.totalUp {
                    HStack(spacing: 6) {
                        BruutGlyphView(glyph: .up, size: 9, color: BruutColor.text)
                            .accessibilityHidden(true)
                        (Text(Units.total(total) + " " + Units.current.symbol).fontWeight(.semibold).foregroundStyle(BruutColor.text)
                            + Text(" on last \(name(k.summary))").foregroundStyle(BruutColor.grey1))
                    }
                    .font(BruutFont.text(14, .medium, typeSize))
                    .foregroundStyle(BruutColor.text)
                    .padding(.top, 14)
                    .opacity(upsShown ? 1 : 0)
                    .animation(reduceMotion ? Motion.fade : Motion.settle.delay(Double(r.ups.count) * Motion.stagger), value: upsShown)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Up \(Units.total(total)) \(Units.current.spoken) on last \(name(k.summary))")
                    .accessibilityIdentifier("doneVolume")
                }
            }
            .padding(.top, 22)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("doneReceipt")
        }
    }

    /// The bare glyph, the name, "65 × 8 · was 60 × 8", and "▲ 5 lb" in white.
    private func upRow(_ up: DoneReceipt.Up, divider: Bool) -> some View {
        HStack(spacing: 12) {
            BruutLiftIcon(key: BruutIcons.key(lift: up.lift), size: 24, color: BruutColor.grey1, centred: true)
                .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(HomeLiftName.shown(up.lift))
                    .font(BruutFont.text(16, .semibold, typeSize))
                    .foregroundStyle(BruutColor.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(up.line)
                    .font(BruutFont.text(13, .regular, typeSize))
                    .foregroundStyle(BruutColor.grey2)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 4) {
                BruutGlyphView(glyph: .up, size: 9, color: BruutColor.text)
                Text(up.gain)
                    .font(BruutFont.wide(15, typeSize))
                    .lineLimit(1)
            }
            .foregroundStyle(BruutColor.text)
            .fixedSize()
        }
        .frame(minHeight: 56)
        .overlay(alignment: .bottom) {
            if divider { Rectangle().fill(BruutColor.hair).frame(height: 1).padding(.leading, 36) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(up.spoken)
    }

    // MARK: First ever

    /// Workout 1: nothing to compare, so the lifts show done with their
    /// starting weights, filling emerald left to right.
    private func firstEver(_ k: DoneSummary) -> some View {
        let lifts = Array(k.report.rows.filter { !$0.skipped }.prefix(6))
        let circle: CGFloat = compact ? 40 : 46
        return VStack(alignment: .leading, spacing: 14) {
            // Home's row of lifts: three or fewer start at the left.
            HomeLineupColumns(circle: circle) {
                ForEach(Array(lifts.enumerated()), id: \.offset) { i, row in
                    VStack(spacing: 6) {
                        ZStack {
                            Circle().fill(i < discsFilled ? BruutColor.green : BruutColor.heroKey)
                            BruutLiftIcon(key: BruutIcons.key(lift: row.lift), size: 22,
                                          color: i < discsFilled ? BruutColor.onGreen : BruutColor.grey2, centred: true)
                        }
                        .frame(width: circle, height: circle)
                        .animation(reduceMotion ? Motion.fade : Motion.settle, value: discsFilled)
                        Text(row.top.isEmpty ? "–" : row.top)
                            .font(BruutFont.wide(14, typeSize))
                            .foregroundStyle(BruutColor.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(HomeLiftName.shown(row.lift)), \(row.best ?? row.top)")
                }
            }
            // A sentence a line, so neither leaves a word or two behind.
            (Text("Starting numbers saved.").fontWeight(.semibold).foregroundStyle(BruutColor.text)
                + Text("\nNext time shows what went up.").foregroundStyle(BruutColor.grey1))
                .font(BruutFont.text(15, .medium, typeSize))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 22)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("doneFirst")
    }

    // MARK: Skipped

    /// "5 lifts skipped ›": one line, opening the workout page, where they're
    /// listed.
    private func skippedLine(_ k: DoneSummary) -> some View {
        let opens = k.calendarWorkout() != nil
        return Button {
            if opens { path.append(.workout) }
        } label: {
            HStack {
                Text(DoneReceipt.skippedLine(k.receipt.skipped))
                    .font(BruutFont.text(15, .regular, typeSize))
                    .foregroundStyle(BruutColor.grey2)
                Spacer(minLength: 8)
                if opens { BruutEndChevron(size: 10, color: BruutColor.grey3) }
            }
            .frame(minHeight: 48)
            .contentShape(.rect)
        }
        .buttonStyle(BruutPressStyle())
        .allowsHitTesting(opens)
        .padding(.top, k.receipt.ups.isEmpty && k.receipt.totalUp == nil ? 10 : 14)
        .accessibilityHint(opens ? "Opens the workout" : "")
        .accessibilityIdentifier("doneSkipped")
    }

    private func name(_ s: WorkoutSummary) -> String {
        s.name.isEmpty ? "Workout" : s.name
    }

    private func spokenSummary(_ k: DoneSummary) -> String {
        let s = k.summary
        let minutes = s.duration < 60 ? "under a minute" : "\(Int((s.duration / 60).rounded())) minutes"
        var out = "Workout \(k.receipt.number). \(name(s)), \(Day.header(s.finished)). \(minutes), \(s.setsText), \(s.liftsText), \(Units.total(s.volume)) \(Units.current.spoken) lifted"
        if !s.records.isEmpty { out += ", \(s.recordsText)" }
        return out + "."
    }

    // MARK: Saving

    /// Shown only when Apple Health didn't take the workout: a caution
    /// headline, with the way out. The log itself is already safe on the
    /// phone. When it saved, the receipt says nothing about saving.
    private var notSavedCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            StateHeadline(kind: .caution, title: "Didn’t reach Apple Health",
                          line: "Your workout is safe in Bruut. Health didn’t take it, so it won’t count in Fitness until it does.",
                          size: .compact) {
                cautionMark
            }
            HStack(spacing: Space.g2) {
                Button { session.saveToHealth() } label: { Label("Try again", systemImage: "arrow.clockwise") }
                    .buttonStyle(BruutSecondaryStyle())
                    .accessibilityIdentifier("retryHealthSave")
                Button {
                    UIPasteboard.general.string = session.summaryText
                    copied = true
                    Feel.success()
                } label: {
                    Label(copied ? "Copied" : "Copy as text", systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(BruutSecondaryStyle())
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
        }
        .boardCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("notSavedCard")
    }

    /// Caution is never colour alone: the warning glyph on amber at 14%.
    private var cautionMark: some View {
        ZStack {
            Circle().fill(StateTone.disc(.caution))
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(StateTone.tint(.caution))
        }
        .frame(width: MarkSize.row.diameter, height: MarkSize.row.diameter)
        .accessibilityHidden(true)
    }

    // MARK: Actions

    /// Share (128 wide) and Done (the rest): both quiet pills, Done the
    /// brighter. Red is only Start, Resume and Finish.
    /// At the accessibility sizes they stack, Done first; on the small
    /// iPhone Share is then at the receipt's end instead.
    @ViewBuilder private var actions: some View {
        if typeSize.isAccessibilitySize {
            VStack(spacing: 10) {
                doneButton
                if !session.hasStoppedWork, !tight { shareButton }
            }
        } else {
            HStack(spacing: 10) {
                if !session.hasStoppedWork { shareButton.frame(width: 128) }
                doneButton
            }
        }
    }

    private var shareButton: some View {
        Button { path.append(.share) } label: {
            Label("Share", systemImage: "square.and.arrow.up")
        }
        .buttonStyle(BruutSecondaryStyle(height: BruutButton.primaryHeight))
        .accessibilityIdentifier("shareWorkout")
    }

    private var doneButton: some View {
        Button { session.close() } label: { Text("Done") }
            .buttonStyle(BruutSecondaryStyle(height: BruutButton.primaryHeight, strong: true))
            .accessibilityLabel("Done")
            .accessibilityIdentifier("saveWorkout")
    }

    // MARK: Entrance

    /// The beats (notes §2): 0.00 the page and `Feel.lgrDone()` (a plain
    /// success for a short session), the numbers rolling from 0; 0.45 the
    /// plate falls 36 pt (230 ms); 0.68 it lands with the one strong haptic,
    /// the set rolls from the old best and today's square takes its medal;
    /// 0.90 the Up rows rise. With no record there is nothing to wait for:
    /// the numbers roll in 0.6 s and the rows rise at 0.30. The first workout
    /// fills its discs instead, and its one success waits for the last.
    /// Reduce Motion: everything fades, the plate appears in place, and its
    /// catch is the one haptic. Never confetti, sparkles or a glow.
    private func enter(_ k: DoneSummary) async {
        guard !entered else { settle(); return }
        entered = true
        let short = k.summary.sets <= 2
        let gold = k.receipt.gold
        // One haptic a moment: the first workout's waits for its discs, and
        // under Reduce Motion the medal's catch is already at 0.
        let discs = k.receipt.firstEver && !short && !gold
        let catchesNow = reduceMotion && gold
        if !discs && !catchesNow {
            if short { Feel.success() } else { Feel.lgrDone() }
        }
        if Motion.uiTesting { settle(); return }
        if reduceMotion {
            withAnimation(Motion.fade) {
                rolled = true
                plateDown = true
                landed = true
                upsShown = true
                discsFilled = 6
            }
            if gold { Feel.lgrMedalCatch() }
            if discs { Feel.lgrDone() }
            return
        }
        // With a record the count-up lasts as long as the plate's sequence.
        withAnimation(gold ? Animation.easeOut(duration: 0.9) : Motion.draw) { rolled = true }
        if gold {
            try? await Task.sleep(for: .milliseconds(450))
            if Task.isCancelled { settle(); return }
            if short {
                // A short session: the plate is there, it doesn't fall.
                withAnimation(Motion.fade) { plateDown = true }
            } else {
                withAnimation(.easeIn(duration: 0.23)) { plateDown = true }
            }
            try? await Task.sleep(for: .milliseconds(230))
            if Task.isCancelled { settle(); return }
            Feel.lgrMedalCatch(ownTap: false)
            withAnimation(Motion.change) { landed = true }
            try? await Task.sleep(for: .milliseconds(220))
        } else {
            try? await Task.sleep(for: .milliseconds(300))
        }
        if Task.isCancelled { settle(); return }
        if k.receipt.firstEver {
            for i in 1...6 {
                discsFilled = i
                try? await Task.sleep(for: .milliseconds(55))
                if Task.isCancelled { settle(); return }
            }
            if discs { Feel.lgrDone() }
        } else {
            upsShown = true
        }
    }

    /// Everything at rest, with no motion: after UI tests, an interrupted
    /// entrance, or coming back from Share.
    private func settle() {
        rolled = true
        plateDown = true
        landed = true
        upsShown = true
        discsFilled = 6
    }

    // MARK: Kept for the receipt's logic and the logger

    /// The change against last time: the report's own trend when it has
    /// one, else the coach's facts: the top weight, where less help is up on
    /// an assisted lift, then the total reps when every weight is the same.
    static func change(_ row: CompletionReport.LiftRow) -> LgrChange? {
        guard !row.skipped else { return nil }
        if let t = row.trend {
            let kind: LgrChange.Kind
            switch t.kind {
            case .up: kind = .up
            case .down: kind = .down
            case .same: kind = .same
            case .first: kind = .first
            }
            return LgrChange(kind: kind, text: t.short, spoken: t.spoken)
        }
        guard let facts = row.coach, let before = facts.last, let now = facts.today.top, let was = before.top else { return nil }
        if Units.number(now.load) != Units.number(was.load) {
            let gap = Units.gap(now.load, was.load)
            let amount = "\(gap) \(Units.current.symbol)", said = "\(gap) \(Units.current.spoken)"
            if facts.today.assisted {
                return now.load < was.load
                    ? LgrChange(kind: .up, text: amount + " less help", spoken: said + " less help than last time")
                    : LgrChange(kind: .down, text: amount + " more help", spoken: said + " more help than last time")
            }
            return now.load > was.load ? LgrChange(kind: .up, text: "+" + amount, spoken: "up \(said) on last time")
                                       : LgrChange(kind: .down, text: "−" + amount, spoken: "\(said) under last time")
        }
        guard before.loads == facts.today.loads else { return nil }
        let reps = facts.today.total - before.total
        if reps == 0 { return LgrChange(kind: .same, text: "Same", spoken: "same as last time") }
        let amount = "\(abs(reps)) \(abs(reps) == 1 ? "rep" : "reps")"
        return reps > 0 ? LgrChange(kind: .up, text: "+" + amount, spoken: "\(amount) more than last time")
                        : LgrChange(kind: .down, text: "−" + amount, spoken: "\(amount) fewer than last time")
    }

    /// The next weight is above today's top.
    static func raised(_ today: String, _ next: String) -> Bool {
        guard let a = Double(today.filter { $0.isNumber || $0 == "." }),
              let b = Double(next.filter { $0.isNumber || $0 == "." }) else { return false }
        return b > a && !today.hasPrefix("+") && !next.hasPrefix("+")
    }

    /// "× 5" from "3 × 5"; nothing from "3 sets".
    static func repsTail(_ scheme: String) -> String {
        guard let cut = scheme.range(of: " × ") else { return "" }
        return " × " + scheme[cut.upperBound...]
    }
}

/// The receipt's own pages: Share, and the workout page.
enum DoneRoute: Hashable {
    case share, workout
}

/// Unbounded without its own space over and under it (`HomeInk`), where the
/// receipt has no height to spare.
private struct DoneTight: ViewModifier {
    let on: Bool
    let size: CGFloat
    @Environment(\.dynamicTypeSize) private var type

    @ViewBuilder
    func body(content: Content) -> some View {
        if on { content.homeInk(HomeInk.value, size: size, type) } else { content }
    }
}

/// One day of the receipt's week.
struct DoneWeekDay: Identifiable, Equatable {
    /// 0 for Monday.
    let index: Int
    let done: Bool
    /// The lift icon of the workout saved that day.
    let icon: String
    let isToday: Bool
    var date = Date.distantPast
    var id: Int { index }

    /// The day as the week strip draws it (`TrnDayStrip`): done is green,
    /// and on a record day today's tile takes the medal.
    func row(medal: Bool) -> HomeRowDay {
        HomeRowDay(index: index, date: date, look: done ? .done : .none, icon: icon, record: isToday && medal,
                   isToday: isToday, spoken: spoken(medal: medal))
    }

    func spoken(medal: Bool) -> String {
        let names = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
        var out = names[index]
        if isToday { out += ", today" }
        out += done ? (isToday && medal ? ", trained, a record" : ", trained") : ", nothing logged"
        return out
    }

    /// Monday to Sunday: `trained` maps a day to the workout saved on it,
    /// `start` is the Monday.
    static func week(trained: [Int: String], today: Int, start: Date = .distantPast,
                     calendar: Calendar = .current) -> [DoneWeekDay] {
        (0..<7).map { i in
            let name = trained[i]
            return DoneWeekDay(index: i, done: name != nil, icon: name.map { BruutIcons.key(workout: $0) } ?? "generic",
                               isToday: i == today, date: calendar.date(byAdding: .day, value: i, to: start) ?? start)
        }
    }
}

/// Everything the Done screen shows, worked out once when the workout is
/// finished (`WorkoutSession.finish()` keeps it as `doneSummary`), after the
/// workout is in the log. Done used to rebuild this on every read of its
/// body (the completion report, every badge rule over the whole log, the
/// week's summary) until its first `onAppear`: several times over before its
/// first frame.
struct DoneSummary {
    let summary: WorkoutSummary
    let report: CompletionReport
    /// What the Stories cards show, from the same summary and report.
    let story: StoryWorkout
    /// The volume of the last workout with the same name, when there is one.
    let lastVolume: Int?
    /// Lift badges this workout earned.
    let badges: [LiftBadge]
    /// Every lift badge, for the earn moment (`badgeMoments`).
    let allBadges: [BadgeInfo]
    /// What each lift did, as the day card shows it (`TrainDoneLift`).
    let done: [TrainDoneLift]
    /// Each lift's kit, for the switcher's keys, and its share of sets done.
    let glyphs: [EquipmentGlyph.Kind]
    let shares: [Double]
    /// The week, with this workout in it.
    let week: Week
    /// "Bench Press · set 2: felt fast", one per set with a note.
    var setNotes: [String] = []
    /// Each lift's ticked sets' reps in order, by lift id, for its Done row.
    var todayReps: [String: [Int]] = [:]
    /// Build 29's receipt: the number, the Up list, the skipped count.
    var receipt = DoneReceipt(number: 1, ups: [], skipped: 0, totalUp: nil, firstEver: false, gold: false)
    /// The week as the receipt draws it, and its count against the
    /// program's days (a six-day program is "4 of 6").
    var weekDays: [DoneWeekDay] = []
    var weekDone = 0
    var weekTarget = 1
    /// When the workout began: its key in the log.
    var began = Date.distantPast

    /// The saved workout as the workout page opens it; nil if the log
    /// doesn't hold it (a failed save).
    func calendarWorkout() -> CalendarWorkout? {
        guard let log = TrainingLog.logs.last(where: { abs($0.date.timeIntervalSince(began)) < 1 }) else { return nil }
        return CalendarWorkout(log: log, sets: PlateWall.currentSets(now: HomeDemo.now).filter { $0.date == log.date })
    }

    /// This week's squares and counts, and the app's one streak.
    struct Week {
        let squares: [WeekSquare]
        let done: Int
        let target = 1
        let streak: Int
        let detail: String
    }

    static func make(session: WorkoutSession) -> DoneSummary {
        let summary = session.summary ?? .empty
        let began = session.startedAt ?? summary.finished.addingTimeInterval(-summary.duration)
        let report = CompletionReport.make(lifts: session.lifts, sets: session.sets,
                                           programLifts: session.programLifts, prescriptions: session.prescriptions,
                                           fromProgram: session.isProgramSession, finishedStart: began)
        let story = StoryWorkout.finished(summary: summary, report: report, lifts: session.lifts, sets: session.sets)
        let lists: [[SetEntry]] = session.lifts.map { (lift: Lift) -> [SetEntry] in session.sets[lift.id] ?? [] }
        // The ticked sets as the log keeps them, so the card reads as Train's.
        var logged: [LoggedSet] = []
        var position = 0
        for lift in session.lifts {
            for s in session.sets[lift.id] ?? [] where s.done {
                logged.append(LoggedSet(lift: lift.name, date: began, position: position, weight: s.weight, reps: s.reps,
                                        repsRight: s.repsRight, rpe: s.rpe, record: s.isRecord, note: s.note,
                                        equipment: lift.kit))
                position += 1
            }
        }
        // The badge rules run once, for both lists.
        let all = LiftBadge.all
        let visits = TrainingLog.verifiedVisits(TrainingLog.logs, now: summary.finished)
        let number = DoneReceipt.number(logs: visits, began: began)
        let last = lastVolume(name: summary.name, before: began)
        var shared = story
        shared.number = number
        var done = DoneSummary(summary: summary, report: report, story: shared,
                           lastVolume: last,
                           badges: earned(all, since: began),
                           allBadges: all.map(\.info),
                           done: TrainDoneLift.lifts(logged),
                           glyphs: session.lifts.map(\.glyph),
                           shares: lists.map { list in list.isEmpty ? 0 : Double(list.filter(\.done).count) / Double(list.count) },
                           week: week(logs: TrainingLog.logs, now: summary.finished, calendar: TrainingLog.calendar,
                                      streak: TrainingLog.summary(now: summary.finished).streak),
                           setNotes: setNotes(session),
                           todayReps: session.lifts.reduce(into: [:]) { out, lift in
                               out[lift.id] = (session.sets[lift.id] ?? []).filter(\.done).map(\.reps)
                           })
        done.receipt = DoneReceipt.make(report: report, volume: summary.volume, lastVolume: last, number: number)
        done.began = began
        let program = UserDefaults.standard.string(forKey: TodayWorkout.programKey) ?? ""
        let days = receiptWeek(visits: visits, name: summary.name, now: summary.finished, calendar: TrainingLog.calendar)
        done.weekDays = days
        done.weekDone = days.filter(\.done).count
        done.weekTarget = max(done.weekDone, HomeView.weekTarget(now: summary.finished, program: program))
        return done
    }

    /// The receipt's week, Monday first: the days with a workout saved (this
    /// one on today), each with its workout's icon. The walk's week
    /// (`-homeWeek`, UI tests only) stands in for the log's, as on Home.
    static func receiptWeek(visits: [WorkoutLog], name: String, now: Date, calendar: Calendar) -> [DoneWeekDay] {
        let start = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? calendar.startOfDay(for: now)
        let today = HomeWeek.dayIndex(now, calendar: calendar)
        var trained: [Int: String] = [:]
        if let demo = HomeDemo.week {
            for i in demo.trained { trained[i] = "" }
        } else {
            for v in visits where v.date >= start && v.date <= now {
                guard let i = calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: v.date)).day,
                      (0..<7).contains(i) else { continue }
                trained[i] = v.name ?? ""
            }
        }
        trained[today] = name
        return DoneWeekDay.week(trained: trained, today: today, start: start, calendar: calendar)
    }

    /// The notes on the workout's sets, in order: "Bench Press · set 2: …".
    static func setNotes(_ session: WorkoutSession) -> [String] {
        var lines: [String] = []
        for lift in session.lifts {
            let children = Dictionary(grouping: session.drops[lift.id] ?? [], by: \.parent)
            for (i, row) in (session.sets[lift.id] ?? []).enumerated() {
                let label = "\(HomeLiftName.shown(lift.name)) · set \(i + 1)"
                if row.done, let note = row.note { lines.append("\(label): \(note)") }
                for (k, drop) in (children[row.id] ?? []).enumerated() where drop.done {
                    if let note = drop.note { lines.append("\(label) · drop \(DropSets.label(k)): \(note)") }
                }
            }
        }
        return lines
    }

    /// Lift badges earned from this workout on: the rules date a badge by
    /// the log entry that earned it, which for this workout is its start.
    static func earned(_ all: [LiftBadge], since began: Date) -> [LiftBadge] {
        let from = began.addingTimeInterval(-60)
        return all
            .filter { b in
                guard !b.locked, let on = b.earnedOn else { return false }
                return on >= from
            }
            .sorted { ($0.earnedOn ?? .distantPast) < ($1.earnedOn ?? .distantPast) }
    }

    /// The last workout with this name before this one, from the log.
    static func lastVolume(name: String, before began: Date) -> Int? {
        guard !name.isEmpty else { return nil }
        let cutoff = began.addingTimeInterval(-1)
        let last = TrainingLog.logs
            .filter { ($0.name == name) && ($0.date < cutoff) && TrainingLog.occurred($0, by: began) }
            .max { $0.date < $1.date }
        return last?.volume
    }

    /// Match the verified visits and Monday boundary on Profile and
    /// Progress. Session counts and days are distinct; `streak` is the
    /// weeks on target those pages show (`TrainingLog.summary(now:)`).
    static func week(logs: [WorkoutLog], now: Date, calendar: Calendar, streak: Int) -> Week {
        let visits = TrainingLog.verifiedVisits(logs, now: now)
        let history = TrainingCalendar(visits: visits.map(\.date), now: now, calendar: calendar)
        let count = history.visits.filter { $0 >= history.week }.count
        let done = history.days.filter { $0 >= history.week }.count
        let detail = "\(count) \(count == 1 ? "workout" : "workouts") · \(done) \(done == 1 ? "day" : "days")"
        let days = HomeWeekDay.week(logs: visits, restDays: [], now: now, calendar: history.calendar)
        let squares = days.enumerated().map { pair in
            WeekSquare(id: pair.offset, letter: pair.element.letter, kind: square(pair.element.kind),
                       isToday: pair.element.isToday)
        }
        return Week(squares: squares, done: done, streak: streak, detail: detail)
    }

    private static func square(_ k: HomeWeekDay.Kind) -> WeekSquare.Kind {
        switch k {
        case .trained: .trained
        case .record: .record
        case .rest: .rest
        case .open: .open
        case .today: .today
        case .future: .future
        }
    }
}

/// A lift's change against last time, as its Done row's chip shows it.
struct LgrChange: Equatable {
    enum Kind: Equatable { case up, same, down, first }
    let kind: Kind
    /// "+5 lb", "+2 reps", "Same", "Baseline".
    let text: String
    let spoken: String
}

/// "Next 235 × 5" (home.js NEXT): the coach's pen writes the number when it
/// goes up from today's.
struct LgrNextChip: View {
    let id: String
    /// Today's number, when the pen should rewrite it.
    let old: String?
    let new: String
    var tail = ""
    var delay: Double = 0
    var haptic = false
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let font = BruutFont.text(11, .bold, type)
        HStack(spacing: 4) {
            Text("Next").foregroundStyle(BruutColor.grey1)
            HStack(spacing: 0) {
                LgrPenNumber(id: id, old: old, new: new, font: font, color: BruutColor.text, delay: delay, haptic: haptic)
                if !tail.isEmpty { Text(tail).foregroundStyle(BruutColor.text) }
            }
        }
        .font(font)
        .monospacedDigit()
        .lineLimit(1)
        .padding(.horizontal, 7)
        .frame(minHeight: 18)
        .background(RoundedRectangle(cornerRadius: BruutRadius.chip, style: .continuous).fill(BruutColor.chip))
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Next \(new)\(tail)")
    }
}

/// Why (lg-view.js, a Done row's page): today's sets, the change against
/// last time, what the coach saw, and what next time starts on.
struct LgrWhyPage: View {
    let row: CompletionReport.LiftRow
    let next: CompletionReport.NextLine?
    let change: LgrChange?
    let reps: [Int]
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        LgrPage(title: HomeLiftName.shown(row.lift), back: "Back to Done") {
            section("Today") {
                Text(row.best ?? "Skipped")
                    .font(BruutFont.wide(22, type))
                    .foregroundStyle(row.record ? BruutColor.gold : BruutColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(reps.isEmpty ? row.setsText : "\(row.setsText) · \(reps.map(String.init).joined(separator: " · ")) reps")
                    .font(BruutFont.text(14, .medium, type))
                    .foregroundStyle(BruutColor.grey2)
                if let change {
                    HStack(spacing: 8) {
                        switch change.kind {
                        case .up: BruutChip(kind: .up(change.text))
                        default: BruutChip(kind: .neutral(change.text))
                        }
                        Text(change.spoken)
                            .font(BruutFont.text(13, .medium, type))
                            .foregroundStyle(BruutColor.grey1)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            if let coach = row.coach {
                section("What the coach saw") {
                    Text(coach.compact)
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                    CoachDetail(facts: coach)
                }
                .accessibilityIdentifier("doneCoach")
            }
            if let next {
                section(next.targetReview ? "Target" : "Next time") {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        LgrPenNumber(id: "why-next-\(row.id)", old: DoneView.raised(row.top, next.top) ? row.top : nil,
                                     new: next.top, font: BruutFont.wide(22, type), delay: 0.3, haptic: true)
                        Text(DoneView.repsTail(next.scheme))
                            .font(BruutFont.wide(22, type))
                            .foregroundStyle(BruutColor.text)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(next.top)\(DoneView.repsTail(next.scheme))")
                    Text(next.verdict)
                        .font(BruutFont.text(13, .semibold, type))
                        .foregroundStyle(BruutColor.grey1)
                    Text(next.text)
                        .font(BruutFont.text(14, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier("doneNext")
            }
        }
        .accessibilityIdentifier("doneWhy")
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            BruutEyebrow(text: title)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: BruutRadius.card, style: .continuous).fill(BruutColor.surface))
    }
}

/// Explicit local disclosure only. No background reads, Health access,
/// share-card content or saved ratio. Read again after a local correction.
private struct CoachDetail: View {
    let facts: CoachFacts
    @State private var showRatio = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(facts.detail)
            if facts.blocks.count > 1 {
                DisclosureGroup("Compare time windows") {
                    ForEach(facts.blocks, id: \.days) { block in
                        Text("\(block.days) days · \(block.totals.count) visits · \(block.totals.first ?? 0) to \(block.totals.last ?? 0) reps")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            if facts.canCompareRatio && ExternalAccess.featuresOn {
                Button(showRatio ? "Hide body-weight comparison" : "Compare with logged body weight") {
                    showRatio.toggle()
                }
                .foregroundStyle(Color.white)
                if showRatio {
                    Text(ratioText)
                }
            }
        }
        .font(.subheadline)
        .foregroundStyle(BruutColor.grey2)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
    }

    private var ratioText: String {
        let entries = BodyStore.shared.weights
        func latest(_ date: Date) -> WeightEntry? {
            guard let item = entries.last(where: { $0.date <= date }),
                  entries.filter({ $0.date == item.date }).count == 1 else { return nil }
            return item
        }
        guard let prior = facts.previous, let before = latest(prior.date), let after = latest(facts.today.date),
              let line = facts.ratio(previousKg: before.kilograms, previousAt: before.date,
                                     todayKg: after.kilograms, todayAt: after.date)
        else { return "This comparison needs a separate logged weigh-in within seven days before each visit." }
        return line
    }
}
