import Charts
import SwiftUI

/// Something Bruut noticed across training, food, sleep, labs and health.
/// Worked out on the phone from your own data; patterns, never a diagnosis.
struct Insight: Identifiable {
    enum Tone { case watch, good, flat }
    enum Area: String, CaseIterable { case training = "Training", food = "Food", sleep = "Sleep", labs = "Labs", health = "Health" }

    let id: String
    let tone: Tone
    let area: Area
    let title: String
    let detail: String
    let when: String
    var hasWhy = false

    /// None are worked out from the log yet, so a real account has none and
    /// Home hides the section. The screenshot walk shows the samples.
    static var all: [Insight] { Motion.uiTesting ? samples : [] }

    private static let samples: [Insight] = [
        .init(id: "bench", tone: .watch, area: .training, title: "Bench stalled 3 weeks", detail: "Protein and sleep are both down.", when: "Today", hasWhy: true),
        .init(id: "squat", tone: .good, area: .training, title: "Squat up 15 lb in 4 weeks", detail: "Your best block yet. You hit protein on 26 of 28 days.", when: "Dec 14"),
        .init(id: "dinner", tone: .watch, area: .sleep, title: "Readiness drops after late dinners", detail: "After the 5 nights you ate past 10 pm, readiness averaged 61 against your 79.", when: "Dec 10"),
        .init(id: "vitd", tone: .flat, area: .labs, title: "Vitamin D was low in March", detail: "D3 has been in your stack since. Your June panel will show if it worked.", when: "Dec 2"),
        .init(id: "rhr", tone: .good, area: .health, title: "Resting heart rate down 4 bpm", detail: "Since you added two cardio sessions a week in October.", when: "Nov 28"),
    ]
}

/// The one insight that reaches Home, under readiness, as a board: the tag
/// in white, the date on the right, what Bruut saw, its tone in words and
/// a quiet "See why". Its copy is the sample insight, so Home shows it
/// only while `Insight.all` has one (the screenshot walk).
struct InsightCard: View {
    @State private var showsWhy = false

    var body: some View {
        Button { showsWhy = true } label: {
            Board("Bruut noticed") {
                Text("Today").boardTag(14).foregroundStyle(Sprint.muted)
            } content: {
                VStack(alignment: .leading, spacing: Space.g2) {
                    Text("Bench has stalled for 3 weeks").tTitle()
                    Text("Protein has averaged 151 of your 200 g, and you've slept about 6 hours before push days.")
                        .tSub()
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(alignment: .center, spacing: Space.g3) {
                        ToneStrip(tone: .watch)
                        Spacer(minLength: Space.g2)
                        QuietButton(title: "See why", icon: "chevron.right")
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, Space.g3)
                .padding(.bottom, Space.g2)
            }
            .contentShape(.rect)
        }
        .pressFeel()
        .accessibilityIdentifier("insightCard")
        .sheet(isPresented: $showsWhy) { WhySheet() }
    }
}

/// Why a lift stalled, as an info sheet: the flat stretch, what moved with
/// it, how sure we are, and three things to try for 2 weeks.
struct WhySheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var tried: Set<Int> = []

    private let trend: [Double] = [246, 251, 256, 261, 266, 270, 270, 269, 270]
    private let tries = [
        ("Add 40 g of protein", "A shake after training covers most of it.", "Add"),
        ("Lights out by 10:45 on push nights", "A reminder at 10:15 the night before.", "Remind me"),
        ("Reset: 3 × 8 at 210", "One week lighter, then retest 230 × 6.", "Use"),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g3) {
                SheetHeader(title: "Why bench stalled") { dismiss() }
                    .padding(.top, Space.g4)
                trendBoard
                changedBoard
                confidence
                triesBoard
                Text("Patterns, not proof. Bruut shows what moved alongside your lift, and checks back in 2 weeks.")
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Space.g1)
            }
            .sprintScreen()
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .bruutBackground()
        .safeAreaInset(edge: .bottom) {
            Button("Start the 2-week plan") { dismiss() }
                .buttonStyle(.sprint(.secondary, .large))
                .padding(.horizontal, Space.gutter)
                .padding(.vertical, Space.g2)
                .background(Sprint.bg)
        }
        .bruutSheet([.medium, .large])
    }

    private var trendBoard: some View {
        Board("Bruut noticed") {
            Text("Since Nov 9").boardTag(14).foregroundStyle(Sprint.muted)
        } content: {
            VStack(alignment: .leading, spacing: Space.g2) {
                HeroNumber(value: "270", unit: "lb estimated max")
                chart
            }
            .padding(14)
        }
    }

    private var chart: some View {
        // Charts' builders run off the main actor: read the colours here.
        let amber = Sprint.amber
        let line = Color.white
        let values = trend
        return Chart {
            RectangleMark(xStart: .value("From", 5), xEnd: .value("To", values.count - 1), yStart: .value("Low", 240), yEnd: .value("High", 276))
                .foregroundStyle(amber.opacity(0.10))
                .annotation(position: .overlay, alignment: .topLeading) {
                    Label("3 weeks flat", systemImage: "pause.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(amber)
                        .padding(4)
                }
            ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                LineMark(x: .value("Week", i), y: .value("Max", v))
                    .foregroundStyle(line)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            PointMark(x: .value("Week", values.count - 1), y: .value("Max", values.last ?? 0))
                .foregroundStyle(amber)
        }
        .chartYScale(domain: 240.0...276.0)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .frame(height: 90)
        .modifier(DrawIn())
        .accessibilityLabel("Estimated max rose from 246 to 270 pounds, then stayed at 270 for 3 weeks")
    }

    private var changedBoard: some View {
        Board("What changed") {
            EmptyView()
        } content: {
            VStack(spacing: 0) {
                factor(.watch, "Protein", "151 g", "A day for 3 weeks. It was 196 g while bench was climbing.")
                factor(.watch, "Sleep before push days", "6:04", "Was 7:25. Your best bench sessions followed 7 hours or more.")
                factor(.flat, "Same target 6 times", "230 × 6", "The weight hasn't moved since Nov 9, so neither has the max.")
                factor(.good, "Not the cause", "", "Weekly sets, bodyweight and HRV are all steady.", divider: false)
            }
        }
    }

    private var confidence: some View {
        HStack(spacing: Space.g2) {
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { i in
                    Rectangle()
                        .fill(i < 2 ? Color.white : Color.white.opacity(0.12))
                        .frame(width: 14, height: 5)
                }
            }
            Text("Medium confidence: 9 bench sessions, 21 nights and 19 days of food.")
                .tSub()
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Space.g1)
        .accessibilityElement(children: .combine)
    }

    private var triesBoard: some View {
        Board("Try this for 2 weeks") {
            EmptyView()
        } content: {
            VStack(spacing: 0) {
                ForEach(Array(tries.enumerated()), id: \.offset) { i, t in
                    let done = tried.contains(i)
                    HStack(spacing: Space.g3) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t.0).font(.subheadline.weight(.semibold))
                            Text(t.1).font(.caption.weight(.medium)).foregroundStyle(Sprint.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: Space.g2)
                        Button {
                            Feel.selection()
                            _ = tried.insert(i)
                        } label: {
                            QuietButton(title: done ? "Added" : t.2, icon: done ? "checkmark" : "plus")
                        }
                        .buttonStyle(.plain)
                        .disabled(done)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, Space.g2)
                    .overlay(alignment: .bottom) {
                        if i < tries.count - 1 { BoardRule().padding(.leading, 14) }
                    }
                }
            }
        }
    }

    private func factor(_ tone: Insight.Tone, _ title: String, _ value: String, _ sub: String, divider: Bool = true) -> some View {
        HStack(spacing: Space.g3) {
            ToneDot(tone: tone)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(sub).font(.caption.weight(.medium)).foregroundStyle(Sprint.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if !value.isEmpty {
                Text(value).font(.numeralRow).lineLimit(1).fixedSize()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, Space.g3)
        .overlay(alignment: .bottom) {
            if divider { BoardRule().padding(.leading, 14) }
        }
        .accessibilityElement(children: .combine)
    }
}

/// An insight's tone as a glyph on a 14% disc of its colour: a pause in
/// amber for one to watch, a check in green for good news, an equals in
/// steel for steady.
struct ToneDot: View {
    let tone: Insight.Tone

    var body: some View {
        let tint = ToneStrip.tint(tone)
        Image(systemName: ToneStrip.symbol(tone))
            .font(.system(size: 10, weight: .heavy))
            .foregroundStyle(tint)
            .frame(width: 24, height: 24)
            .background(tint.opacity(0.14), in: .circle)
            .accessibilityHidden(true)
    }
}

/// An insight's tone in a line: four short segments and the word, green
/// (worked), amber (stalled) or white (steady), with its glyph, so it never
/// relies on colour alone.
struct ToneStrip: View {
    let tone: Insight.Tone

    var body: some View {
        let tint = Self.tint(tone)
        let lit = tone == .watch ? 3 : 4
        HStack(spacing: Space.g2) {
            HStack(spacing: 3) {
                ForEach(0..<4, id: \.self) { i in
                    Rectangle()
                        .fill(i < lit ? tint : Color.white.opacity(0.12))
                        .frame(width: 14, height: 5)
                }
            }
            Label(Self.word(tone), systemImage: Self.symbol(tone))
                .labelStyle(.titleAndIcon)
                .font(.caption.weight(.bold))
                .foregroundStyle(tint)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.word(tone))
    }

    static func tint(_ tone: Insight.Tone) -> Color {
        switch tone {
        case .watch: Sprint.amber
        case .good: Sprint.done
        case .flat: Sprint.steelInk
        }
    }

    static func symbol(_ tone: Insight.Tone) -> String {
        switch tone {
        case .watch: "pause.fill"
        case .good: "checkmark"
        case .flat: "equal"
        }
    }

    static func word(_ tone: Insight.Tone) -> String {
        switch tone {
        case .watch: "Stalled"
        case .good: "Worked"
        case .flat: "Steady"
        }
    }
}

/// Every insight, good news included, filtered by area: one board each.
struct InsightsListView: View {
    @State private var area: Insight.Area?
    @State private var showsWhy = false

    private var shown: [Insight] { Insight.all.filter { area == nil || $0.area == area } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g3) {
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        Chip(title: "All", selected: area == nil, small: true) { pick(nil) }
                        ForEach(Insight.Area.allCases, id: \.self) { a in
                            Chip(title: a.rawValue, selected: area == a, small: true) { pick(a) }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                VStack(spacing: Space.g3) {
                    ForEach(shown) { n in
                        InsightBoard(insight: n) { showsWhy = true }
                    }
                }
                .sprintAnimation(Motion.glide, value: area)
                if Insight.all.isEmpty {
                    Text("Nothing yet. Insights come from your own logs once there's enough to see a pattern.").tSub()
                        .accessibilityIdentifier("insightsEmpty")
                } else {
                    Text("One insight at a time reaches Home, only when it changes what you do next. The rest wait here.")
                        .tSub()
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .sprintScreen()
            .padding(.top, Space.g2)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .bruutBackground()
        .navigationTitle("Insights")
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showsWhy) { WhySheet() }
    }

    private func pick(_ a: Insight.Area?) {
        guard a != area else { return }
        Feel.selection()
        area = a
    }
}

/// One insight on its own board: "Bruut noticed" and the date, the area,
/// what it saw, its tone, and "See why" when there's more.
private struct InsightBoard: View {
    let insight: Insight
    let why: () -> Void

    var body: some View {
        Board("Bruut noticed") {
            Text(insight.when).boardTag(14).foregroundStyle(Sprint.muted)
        } content: {
            VStack(alignment: .leading, spacing: Space.g2) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(insight.area.rawValue).tCap()
                    Text(insight.title).tTitle()
                    Text(insight.detail)
                        .tSub()
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                HStack(alignment: .center, spacing: Space.g3) {
                    ToneStrip(tone: insight.tone)
                    Spacer(minLength: Space.g2)
                    if insight.hasWhy {
                        Button(action: why) {
                            QuietButton(title: "See why", icon: "chevron.right")
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(minHeight: 44)
            }
            .padding(.horizontal, 14)
            .padding(.top, Space.g3)
            .padding(.bottom, Space.g2)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("insight-\(insight.id)")
    }
}
