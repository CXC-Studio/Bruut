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

/// The one insight that reaches Home, under readiness. Its copy is the
/// sample insight, so Home shows it only while `Insight.all` has one
/// (the screenshot walk).
struct InsightCard: View {
    @State private var showsWhy = false

    var body: some View {
        Button { showsWhy = true } label: {
            VStack(alignment: .leading, spacing: Space.g2) {
                Label("Bruut noticed", systemImage: "info.circle")
                    .font(.caption.weight(.semibold)).foregroundStyle(Sprint.coral)
                Text("Bench has stalled for 3 weeks").tTitle()
                Text("Protein has averaged 151 of your 200 g, and you've slept about 6 hours before push days.").tSub()
                    .multilineTextAlignment(.leading)
                Text("See why").font(.footnote.weight(.semibold)).foregroundStyle(Sprint.coral)
            }
            .panel()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("insightCard")
        .sheet(isPresented: $showsWhy) { WhySheet() }
    }
}

/// Why a lift stalled: the flat stretch, what moved with it, how sure we
/// are, and three things to try for 2 weeks.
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
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.g5) {
                    VStack(alignment: .leading, spacing: Space.g1) {
                        Text("Bruut noticed").font(.caption.weight(.semibold)).foregroundStyle(Sprint.coral)
                        Text("Why bench stalled").tL()
                    }
                    VStack(alignment: .leading, spacing: Space.g2) {
                        HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                            Text("270").nL()
                            Text("lb estimated max since Nov 9").tSub()
                        }
                        chart
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text("What changed").tM().padding(.bottom, Space.g2)
                        factor(.watch, "Protein", "151 g", "A day for 3 weeks. It was 196 g while bench was climbing.")
                        factor(.watch, "Sleep before push days", "6:04", "Was 7:25. Your best bench sessions followed 7 hours or more.")
                        factor(.flat, "Same target 6 times", "230 × 6", "The weight hasn't moved since Nov 9, so neither has the max.")
                        factor(.good, "Not the cause", "", "Weekly sets, bodyweight and HRV are all steady.")
                    }
                    HStack(spacing: Space.g2) {
                        HStack(spacing: 3) {
                            ForEach(0..<3, id: \.self) { i in
                                Capsule().fill(i < 2 ? Sprint.coral : Sprint.s3).frame(width: 14, height: 6)
                            }
                        }
                        Text("Medium confidence: 9 bench sessions, 21 nights and 19 days of food.").tSub()
                    }
                    .accessibilityElement(children: .combine)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Try this for 2 weeks").tM().padding(.bottom, Space.g2)
                        ForEach(Array(tries.enumerated()), id: \.offset) { i, t in
                            HStack(spacing: Space.g3) {
                                dot(Sprint.coralSoft, Image(systemName: "plus"), ink: Sprint.coral)
                                TitleSub(title: t.0, sub: t.1)
                                Spacer(minLength: 0)
                                Button(tried.contains(i) ? "Added" : t.2) { _ = tried.insert(i) }
                                    .buttonStyle(.sprint(tried.contains(i) ? .secondary : .tint, .small))
                                    .disabled(tried.contains(i))
                            }
                            .padding(.vertical, Space.g3)
                        }
                    }
                    Text("Patterns, not proof. Bruut shows what moved alongside your lift, and checks back in 2 weeks.").tSub()
                }
                .sprintScreen()
                .padding(.bottom, 100)
            }
            .scrollIndicators(.hidden)
            .background(Sprint.bg)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button("Start the 2-week plan") { dismiss() }
                    .buttonStyle(.sprint())
                    .padding(.horizontal, Space.g3)
                    .padding(.bottom, Space.g2)
            }
        }
    }

    private var chart: some View {
        Chart {
            RectangleMark(xStart: .value("From", 5), xEnd: .value("To", trend.count - 1), yStart: .value("Low", 240), yEnd: .value("High", 276))
                .foregroundStyle(Sprint.amber.opacity(0.10))
                .annotation(position: .overlay, alignment: .topLeading) {
                    Text("3 weeks flat").font(.caption2.weight(.semibold)).foregroundStyle(Sprint.amber).padding(4)
                }
            ForEach(Array(trend.enumerated()), id: \.offset) { i, v in
                LineMark(x: .value("Week", i), y: .value("Max", v))
                    .foregroundStyle(Sprint.coral)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
            PointMark(x: .value("Week", trend.count - 1), y: .value("Max", trend.last ?? 0))
                .foregroundStyle(Sprint.amber)
        }
        .chartYScale(domain: 240.0...276.0)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .frame(height: 90)
        .modifier(DrawIn())
        .accessibilityLabel("Estimated max rose from 246 to 270 pounds, then stayed at 270 for 3 weeks")
    }

    private func factor(_ tone: Insight.Tone, _ title: String, _ value: String, _ sub: String) -> some View {
        HStack(spacing: Space.g3) {
            ToneDot(tone: tone)
            TitleSub(title: title, sub: sub)
            Spacer(minLength: 0)
            if !value.isEmpty { Text(value).nM() }
        }
        .padding(.vertical, Space.g3)
        .overlay(alignment: .bottom) { Rectangle().fill(Sprint.line).frame(height: 1) }
        .accessibilityElement(children: .combine)
    }

    private func dot(_ fill: Color, _ icon: Image, ink: Color) -> some View {
        icon.font(.system(size: 11, weight: .heavy)).foregroundStyle(ink)
            .frame(width: 24, height: 24)
            .background(fill, in: .circle)
    }
}

/// Amber for watch, green for good, grey for steady.
struct ToneDot: View {
    let tone: Insight.Tone

    var body: some View {
        let fill: Color = tone == .watch ? Sprint.amber : tone == .good ? Sprint.green : Sprint.s3
        Group {
            switch tone {
            case .watch: Text("!").font(.caption.weight(.heavy))
            case .good: Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy))
            case .flat: Text("=").font(.caption.weight(.heavy))
            }
        }
        .foregroundStyle(tone == .flat ? Color.white : Color.black)
        .frame(width: 24, height: 24)
        .background(fill, in: .circle)
        .accessibilityHidden(true)
    }
}

/// Every insight, good news included, filtered by area.
struct InsightsListView: View {
    @State private var area: Insight.Area?
    @State private var showsWhy = false

    private var shown: [Insight] { Insight.all.filter { area == nil || $0.area == area } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g5) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Bruut noticed").tCap()
                    Text("Insights").tXL()
                }
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        chip("All", on: area == nil) { area = nil }
                        ForEach(Insight.Area.allCases, id: \.self) { a in
                            chip(a.rawValue, on: area == a) { area = a }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                VStack(spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { i, n in
                        Button { if n.hasWhy { showsWhy = true } } label: {
                            HStack(alignment: .top, spacing: Space.g3) {
                                ToneDot(tone: n.tone)
                                VStack(alignment: .leading, spacing: Space.g1) {
                                    Text("\(n.area.rawValue) · \(n.when)").tCap()
                                    Text(n.title).tTitle()
                                    Text(n.detail).tSub().multilineTextAlignment(.leading)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, Space.g3)
                            .overlay(alignment: .bottom) { if i < shown.count - 1 { Rectangle().fill(Sprint.line).frame(height: 1) } }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .animation(Motion.calm, value: area)
                if Insight.all.isEmpty {
                    Text("Nothing yet. Insights come from your own logs once there's enough to see a pattern.").tSub()
                        .accessibilityIdentifier("insightsEmpty")
                } else {
                    Text("One insight at a time reaches Home, only when it changes what you do next. The rest wait here.").tSub()
                }
            }
            .sprintScreen()
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showsWhy) { WhySheet() }
    }

    private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.footnote.weight(.semibold))
                .foregroundStyle(on ? Color.black : Sprint.muted)
                .padding(.horizontal, Space.g3)
                .frame(height: 32)
                .background(on ? Color.white : Sprint.s2, in: .capsule)
        }
        .buttonStyle(.plain)
    }
}
