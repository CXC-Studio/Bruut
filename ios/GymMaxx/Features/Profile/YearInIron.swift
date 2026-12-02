import SwiftUI

// Year in Iron: the year's training as full-screen story pages. Tap the
// right of the screen (or Next, or swipe left) to go on, the left to go
// back. Every number comes from YearInIronModel, which reads only what
// was saved; a page with nothing to show is left out.

struct YearInIronView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let recap: YearInIron

    @State private var page = 0
    /// +1 going on, −1 going back, so the page slides the way you went.
    @State private var direction = 1
    @State private var card: Image?

    private var pages: [YearPage] { recap.pages }
    private var still: Bool { reduceMotion || Motion.uiTesting }

    var body: some View {
        let list = pages
        let current = list[min(page, list.count - 1)]
        VStack(alignment: .leading, spacing: Space.g3) {
            HStack(spacing: 4) {
                ForEach(list.indices, id: \.self) { i in
                    Capsule().fill(i <= page ? Color.white : Sprint.s3).frame(height: 3)
                }
            }
            .padding(.top, Space.g2)
            .accessibilityHidden(true)

            HStack(spacing: Space.g3) {
                Caps(text: "Year in Iron · \(String(recap.year))")
                Spacer(minLength: 0)
                IconButton(systemName: "xmark", label: "Close Year in Iron") { dismiss() }
                    .accessibilityIdentifier("yearClose")
            }

            ScrollView {
                pageView(current)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, Space.g2)
                    .padding(.bottom, Space.g4)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .id(page)
            .transition(pageTransition)
            .contentShape(.rect)
            .gesture(SpatialTapGesture().onEnded { e in
                go(e.location.x < 110 ? -1 : 1)
            })
            .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { v in
                let w = v.translation.width, h = v.translation.height
                guard (abs(w) > abs(h)), (abs(w) > 50) else { return }
                go(w < 0 ? 1 : -1)
            })
            .accessibilityElement(children: .contain)
            .accessibilityAction(named: "Next page") { go(1) }
            .accessibilityAction(named: "Previous page") { go(-1) }
            .accessibilityIdentifier("yearPage-\(page)")

            HStack(spacing: Space.g3) {
                if current == .share {
                    shareButton
                } else if page > 0 {
                    Button("Back") { go(-1) }
                        .buttonStyle(.sprint(.secondary, .large))
                        .accessibilityIdentifier("yearBack")
                }
                Button(page == list.count - 1 ? "Done" : "Next") {
                    if page == list.count - 1 { dismiss() } else { go(1) }
                }
                .buttonStyle(.sprint())
                .accessibilityIdentifier("yearNext")
            }
            .padding(.bottom, Space.g3)
        }
        .padding(.horizontal, Space.g5)
        .bruutBackground()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("yearInIronView")
        .task { renderCard() }
    }

    private var pageTransition: AnyTransition {
        if still { return AnyTransition.opacity }
        return AnyTransition.asymmetric(insertion: .move(edge: direction > 0 ? .trailing : .leading).combined(with: .opacity),
                                        removal: .move(edge: direction > 0 ? .leading : .trailing).combined(with: .opacity))
    }

    private func go(_ delta: Int) {
        let next = page + delta
        guard next >= 0 else { return }
        guard next < pages.count else { dismiss(); return }
        direction = delta
        Feel.selection()
        withAnimation(still ? nil : Motion.glide) { page = next }
    }

    // MARK: Pages

    @ViewBuilder private func pageView(_ p: YearPage) -> some View {
        switch p {
        case .cover: cover
        case .volume: volume
        case .topLift: topLift
        case .records: records
        case .streak: streak
        case .habits: habits
        case .heatmap: heatmap
        case .share: sharePage
        }
    }

    private func headline(_ cap: String, _ title: String, gold: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            Caps(text: cap, color: gold ? Sprint.gold : Sprint.muted)
            Text(title)
                .font(.display(46, .black))
                .textCase(.uppercase)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// A big rolled number with its label under it. Longer numbers get a
    /// smaller size, since a rolling number never shrinks to fit.
    private func bigNumber(_ value: String, _ label: String, color: Color = .white) -> some View {
        let size: CGFloat = value.count <= 4 ? 96 : (value.count <= 6 ? 72 : 52)
        return VStack(alignment: .leading, spacing: 0) {
            RollNumber(value, from: RollNumber.zeroed(value), delay: .milliseconds(200),
                       font: .numeral(size, .black), color: color, tick: { Feel.rollTick() })
            Text(label).tTitle().foregroundStyle(Sprint.muted)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value) \(label)")
    }

    private var cover: some View {
        VStack(alignment: .leading, spacing: Space.g6) {
            headline(String(recap.year), "Your year\nin iron")
            bigNumber("\(recap.workouts)", recap.workouts == 1 ? "workout" : "workouts")
            Text("On \(countLabel(recap.daysTrained, "day")) of the year. Here's what they added up to.")
                .font(.title3.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var volume: some View {
        VStack(alignment: .leading, spacing: Space.g6) {
            headline("Weight moved", "Every set,\nadded up")
            bigNumber(WorkoutText.number(recap.volume), "lb lifted")
            if let c = recap.comparison {
                VStack(alignment: .leading, spacing: Space.g2) {
                    Text("That's about \(c.phrase).")
                        .font(.display(30, .heavy))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(c.reference.fact).tSub()
                }
                .accessibilityElement(children: .combine)
            }
            Text("About \(WorkoutText.number(recap.volume / max(1, recap.workouts))) lb a workout. A dumbbell pair counts both bells, and a bodyweight set your body weight.")
                .tSub()
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private var topLift: some View {
        if let top = recap.topLift {
            VStack(alignment: .leading, spacing: Space.g6) {
                headline("Most trained", top.name)
                HStack(spacing: Space.g4) {
                    EquipmentIcon(kind: LiftKit.lift(named: top.name)?.glyph ?? .barbell, size: 44, weight: .regular)
                        .foregroundStyle(Color.white)
                        .frame(width: 72, height: 72)
                        .background(Sprint.s1, in: .rect(cornerRadius: Radius.panel, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(top.sets)").font(.numeral(56, .black))
                        Text("sets across \(countLabel(top.workouts, "workout"))").tTitle().foregroundStyle(Sprint.muted)
                    }
                    .accessibilityElement(children: .combine)
                }
                Text("More sets than any other lift this year.").tSub()
            }
        }
    }

    private var records: some View {
        VStack(alignment: .leading, spacing: Space.g6) {
            headline("Records", recap.records == 1 ? "One new best" : "New bests", gold: true)
            bigNumber("\(recap.records)", recap.records == 1 ? "record" : "records", color: Sprint.gold)
            if !recap.plates.isEmpty {
                HStack(spacing: -10) {
                    ForEach(recap.plates.prefix(6)) { _ in
                        GoldPlateView(compact: true).frame(width: 48, height: 48)
                    }
                }
                .accessibilityHidden(true)
            }
            if !recap.improvements.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Caps(text: "Biggest jumps")
                        .padding(.bottom, Space.g2)
                    ForEach(Array(recap.improvements.enumerated()), id: \.offset) { i, item in
                        HStack(alignment: .firstTextBaseline, spacing: Space.g3) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.lift).tTitle()
                                Text("\(item.from) → \(item.to)").tSub().monospacedDigit()
                            }
                            Spacer(minLength: Space.g2)
                            Text(item.gain)
                                .font(.numeral(20))
                                .foregroundStyle(Sprint.gold)
                        }
                        .padding(.vertical, Space.g3)
                        .overlay(alignment: .bottom) {
                            if i < recap.improvements.count - 1 { Rectangle().fill(Sprint.line).frame(height: 1) }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .card()
            }
        }
    }

    private var streak: some View {
        VStack(alignment: .leading, spacing: Space.g6) {
            headline("Consistency", recap.longestStreak > 0 ? "Week after week" : "Your busiest month")
            if recap.longestStreak > 0 {
                bigNumber("\(recap.longestStreak)", recap.longestStreak == 1 ? "week on target, your longest run" : "weeks on target in a row, your longest run")
            }
            if let m = recap.busiestMonth, let name = recap.busiestMonthName {
                VStack(alignment: .leading, spacing: Space.g3) {
                    Text("\(name) was your busiest month: \(countLabel(recap.months[m - 1], "workout")).")
                        .font(.title3.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    MonthBars(counts: recap.months, highlight: m - 1)
                        .frame(height: 96)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var habits: some View {
        VStack(alignment: .leading, spacing: Space.g6) {
            headline("Your rhythm", recap.favouriteWeekdayName.map { "\($0)s" } ?? "When you train")
            if recap.favouriteWeekday != nil {
                DayBars(days: recap.weekdays, highlight: recap.favouriteWeekday)
                    .frame(height: 110)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(dayLine)
            }
            if let slot = recap.favouriteSlot {
                VStack(alignment: .leading, spacing: Space.g2) {
                    Text("Mostly \(slot.plural)\(recap.favouriteHourText.map { ", \($0)" } ?? "").")
                        .font(.display(30, .heavy))
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(recap.slots.filter { $0.workouts > 0 }, id: \.slot) { s in
                        HStack(spacing: Space.g3) {
                            Text(s.slot.name).tSub().frame(width: 84, alignment: .leading)
                            Bar(value: Double(s.workouts) / Double(max(1, recap.workouts)),
                                tint: s.slot == slot ? Color.white : Sprint.faint, height: 6)
                            Text("\(s.workouts)").tSub().monospacedDigit().frame(minWidth: 28, alignment: .trailing)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    private var dayLine: String {
        recap.weekdays.filter { $0.workouts > 0 }.map { d in
            let names = TrainingLog.calendar.standaloneWeekdaySymbols
            let name = names.indices.contains(d.weekday - 1) ? names[d.weekday - 1] : ""
            return "\(name) \(d.workouts)"
        }.joined(separator: ", ")
    }

    private var heatmap: some View {
        VStack(alignment: .leading, spacing: Space.g6) {
            headline("\(String(recap.year)), day by day", countLabel(recap.daysTrained, "day"))
            YearHeatmapGrid(months: recap.heatmap)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Every day of \(String(recap.year)): \(countLabel(recap.daysTrained, "day")) trained, \(countLabel(recap.records, "record")).")
            HStack(spacing: Space.g4) {
                legend(HeatmapPalette.rest, "Rest")
                legend(HeatmapPalette.trainedMid, "Trained")
                HStack(spacing: Space.g1) {
                    Circle().fill(Sprint.gold).frame(width: 7, height: 7)
                    Text("Record").tCap()
                }
            }
            .accessibilityHidden(true)
            Text("Deeper green is a day that moved more weight.").tSub()
        }
    }

    private func legend(_ color: Color, _ label: String) -> some View {
        HStack(spacing: Space.g1) {
            RoundedRectangle(cornerRadius: 2, style: .continuous).fill(color).frame(width: 10, height: 10)
            Text(label).tCap()
        }
    }

    private var sharePage: some View {
        VStack(alignment: .leading, spacing: Space.g5) {
            headline("That was \(String(recap.year))", "Share\nyour year")
            // The card at its export size, shown at 60%.
            YearShareCard(recap: recap)
                .frame(width: 360, height: 640)
                .scaleEffect(0.6)
                .frame(width: 216, height: 384)
                .clipShape(.rect(cornerRadius: Radius.panel, style: .continuous))
                .sprintStroke(radius: Radius.panel)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Share card: \(shareText)")
        }
    }

    // MARK: Share

    private var shareText: String {
        "My \(String(recap.year)) on Bruut: \(countLabel(recap.workouts, "workout")), \(WorkoutText.number(recap.volume)) lb lifted, \(countLabel(recap.records, "record"))."
    }

    @ViewBuilder private var shareButton: some View {
        Group {
            if let card {
                ShareLink(item: card, subject: Text("My \(String(recap.year)) in iron"), message: Text(shareText),
                          preview: SharePreview("Year in Iron \(String(recap.year))", image: card)) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
            } else {
                ShareLink(item: shareText) { Label("Share", systemImage: "square.and.arrow.up") }
            }
        }
        .buttonStyle(.sprint(.secondary, .large))
        .accessibilityIdentifier("yearShare")
    }

    /// The closing card as a story-size picture (1080 by 1920).
    private func renderCard() {
        let renderer = ImageRenderer(content: YearShareCard(recap: recap).frame(width: 360, height: 640))
        renderer.scale = 3
        if let ui = renderer.uiImage { card = Image(uiImage: ui) }
    }
}

// MARK: - Pieces

/// Workouts in each month as bars, the busiest in white.
private struct MonthBars: View {
    let counts: [Int]
    let highlight: Int?

    var body: some View {
        let peak = max(1, counts.max() ?? 1)
        let letters = ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"]
        HStack(alignment: .bottom, spacing: 5) {
            ForEach(counts.indices, id: \.self) { i in
                VStack(spacing: Space.g1) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(i == highlight ? Color.white : Sprint.s3)
                        .frame(height: max(3, 70 * CGFloat(counts[i]) / CGFloat(peak)))
                    Text(letters.indices.contains(i) ? letters[i] : "")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(i == highlight ? Color.white : Sprint.muted)
                        .dynamicTypeSize(...DynamicTypeSize.xLarge)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Workouts on each weekday, in the calendar's week order.
private struct DayBars: View {
    let days: [YearInIron.DayCount]
    let highlight: Int?

    var body: some View {
        let peak = max(1, days.map(\.workouts).max() ?? 1)
        let symbols = TrainingLog.calendar.veryShortStandaloneWeekdaySymbols
        HStack(alignment: .bottom, spacing: Space.g2) {
            ForEach(days, id: \.weekday) { d in
                VStack(spacing: Space.g1) {
                    Text("\(d.workouts)")
                        .font(.caption.weight(.bold)).monospacedDigit()
                        .foregroundStyle(d.weekday == highlight ? Color.white : Sprint.muted)
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(d.weekday == highlight ? Color.white : Sprint.s3)
                        .frame(height: max(4, 64 * CGFloat(d.workouts) / CGFloat(peak)))
                    Text(symbols.indices.contains(d.weekday - 1) ? symbols[d.weekday - 1] : "")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(d.weekday == highlight ? Color.white : Sprint.muted)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
            }
        }
    }
}

/// The year as twelve rows of days, a month a row: green for a day
/// trained (deeper for more weight), a gold dot for a record.
struct YearHeatmapGrid: View {
    let months: [[YearCell]]
    var gap: CGFloat = 2

    var body: some View {
        let letters = ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"]
        VStack(spacing: gap) {
            ForEach(months.indices, id: \.self) { m in
                HStack(spacing: gap) {
                    Text(letters.indices.contains(m) ? letters[m] : "")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Sprint.muted)
                        .frame(width: 12, alignment: .leading)
                    ForEach(0..<31, id: \.self) { d in
                        if months[m].indices.contains(d) {
                            YearDayCell(cell: months[m][d])
                        } else {
                            Color.clear.aspectRatio(1, contentMode: .fit).frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct YearDayCell: View {
    let cell: YearCell

    var body: some View {
        RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(fill)
            .overlay {
                if cell.level == .record {
                    GeometryReader { g in
                        Circle().fill(Sprint.gold)
                            .frame(width: g.size.width * 0.45, height: g.size.width * 0.45)
                            .position(x: g.size.width / 2, y: g.size.height / 2)
                    }
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: .infinity)
    }

    private var fill: Color {
        switch cell.level {
        case .future: HeatmapPalette.future
        case .rest: HeatmapPalette.rest
        case .trained, .record: HeatmapPalette.trained(cell.tier)
        }
    }
}

/// The year as a 9:16 card: the big numbers, the most-trained lift and the
/// days grid. Flat black, a small wordmark.
struct YearShareCard: View {
    let recap: YearInIron

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("BRUUT").font(Self.face(18)).foregroundStyle(Color.white)
                Spacer()
                Text("Year in Iron").font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
            }
            Spacer(minLength: 0)
            Text(String(recap.year))
                .font(Self.figures(72))
                .foregroundStyle(Color.white)
            VStack(alignment: .leading, spacing: 8) {
                stat("\(recap.workouts)", recap.workouts == 1 ? "workout" : "workouts")
                stat(WorkoutText.compact(recap.volume), "lb lifted")
                stat("\(recap.daysTrained)", recap.daysTrained == 1 ? "day trained" : "days trained")
                if recap.records > 0 {
                    stat("\(recap.records)", recap.records == 1 ? "record" : "records", gold: true)
                }
                if recap.longestStreak > 0 {
                    stat("\(recap.longestStreak)", recap.longestStreak == 1 ? "week, longest streak" : "weeks, longest streak")
                }
            }
            if let top = recap.topLift {
                Text("Most trained: \(top.name)")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Sprint.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            YearHeatmapGrid(months: recap.heatmap, gap: 1.5)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Sprint.bg)
        .environment(\.colorScheme, .dark)
        .dynamicTypeSize(.large)
    }

    /// The display face at a fixed size: the card is a picture, so it
    /// doesn't grow with the phone's text size.
    static func face(_ size: CGFloat) -> Font {
        Font.system(size: size, weight: .black).width(.condensed).italic()
    }

    /// The card's numbers at a fixed size: compressed, upright, fixed-width
    /// figures, like `Font.numeral` without the Dynamic Type scaling.
    static func figures(_ size: CGFloat) -> Font {
        Font.system(size: size, weight: .black).width(.compressed).monospacedDigit()
    }

    private func stat(_ value: String, _ label: String, gold: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(value)
                .font(Self.figures(30))
                .foregroundStyle(gold ? Sprint.gold : Color.white)
            Text(label)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Sprint.muted)
        }
    }
}

// MARK: - Profile's entry

/// Profile's card for the year: open it when it's ready, or a quiet line
/// saying when it will be.
struct YearInIronCard: View {
    let status: YearInIronStatus
    /// Where the Year in Iron cover zooms out of the card, when Profile sets one up.
    var zoom: Namespace.ID? = nil
    let open: () -> Void

    var body: some View {
        switch status {
        case .hidden:
            EmptyView()
        case .ready(let year):
            Button(action: open) {
                HStack(spacing: Space.g4) {
                    VStack(alignment: .leading, spacing: 2) {
                        Caps(text: "Your \(String(year))")
                        Text("Year in Iron")
                            .font(.display(30, .black))
                            .textCase(.uppercase)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text("Your training year, page by page.").tSub()
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Sprint.faint)
                        .accessibilityHidden(true)
                }
                .card(.hero, ghost: .plate)
                .contentShape(.rect)
                .zoomSource(ProfileZoom.yearInIron, in: zoom)
            }
            .pressFeel()
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Year in Iron, your \(String(year)) in training")
            .accessibilityHint("Opens your year as pages")
            .accessibilityIdentifier("yearInIron")
        case .waiting(let year, let workouts, let needed):
            quiet("Year in Iron needs \(YearInIron.minimumWorkouts) workouts in \(String(year)). You've logged \(workouts), so \(needed) to go.")
        case .nextYear:
            quiet("Keep logging. Your first Year in Iron arrives in December.")
        }
    }

    private func quiet(_ text: String) -> some View {
        HStack(spacing: Space.g3) {
            Image(systemName: "calendar")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Sprint.muted)
                .frame(width: 34, height: 34)
                .background(Sprint.s2, in: .circle)
                .accessibilityHidden(true)
            Text(text).tSub().fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(Space.g3)
        .background(Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("yearInIronWaiting")
    }
}
