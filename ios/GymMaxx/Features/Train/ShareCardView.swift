import SwiftUI

/// Share a finished workout as an image: Story (9:16), Square (1:1) or
/// Sticker (no background). Records and streak are on by default; lifts,
/// and so your weights, are off until you turn them on. Records show only
/// the lift's name until then. Made on the phone and shared as a picture:
/// no account, nothing uploaded.
struct ShareCardView: View {
    struct Summary {
        var workout: String
        var date: String
        var muscles: String
        var volume: String
        var time: String
        /// Lifts with a set ticked, of the lifts in the workout.
        var lifts: Int
        var liftsPlanned: Int
        var sets: Int
        /// Lift and set, best record first.
        var records: [(String, String)]
        var liftLines: [(String, String)]
        var streak: Int
        /// Workouts this week, and the week's target, for the dots.
        var weekDone: Int
        var weekTarget: Int
    }

    enum Format: String, CaseIterable, Identifiable {
        case story = "Story", square = "Square", sticker = "Sticker"
        var id: String { rawValue }
        var aspect: CGFloat { self == .story ? 9.0 / 16.0 : 1 }
        var pixels: String { self == .story ? "1080 × 1920" : "1080 × 1080" }
    }

    @Environment(\.dismiss) private var dismiss
    let summary: Summary
    @State private var format: Format = .story
    @State private var showsRecords = true
    @State private var showsStreak = true
    @State private var showsLifts = false
    @State private var rendered: Image?

    var body: some View {
        VStack(spacing: Space.g4) {
            HStack {
                IconButton(systemName: "xmark", label: "Close") { dismiss() }
                Text("Share workout").tTitle().frame(maxWidth: .infinity)
                Color.clear.frame(width: 40, height: 40)
            }
            Picker("Format", selection: $format) {
                ForEach(Format.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("shareFormat")

            card
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(Motion.calm, value: format)
                .animation(Motion.calm, value: showsLifts)
                .accessibilityElement()
                .accessibilityLabel("Share card preview: \(summary.workout), \(summary.volume) pounds, \(summary.time)")

            HStack(spacing: Space.g2) {
                chip("Records", $showsRecords)
                chip("Streak", $showsStreak)
                chip("Lifts", $showsLifts)
                Spacer(minLength: 0)
            }
            Text(showsLifts ? "Your weights are on the card." : "Weights are hidden. Turn on Lifts to show them.").tSub()
                .frame(maxWidth: .infinity, alignment: .leading)

            if let rendered {
                ShareLink(item: rendered, preview: SharePreview("\(summary.workout) card", image: rendered)) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.sprint())
                .accessibilityIdentifier("shareOut")
            }
        }
        .padding(Space.g4)
        .background(Sprint.bg)
        .task(id: renderKey) { render() }
    }

    private var renderKey: String { "\(format.rawValue)\(showsRecords)\(showsStreak)\(showsLifts)" }

    private var card: some View {
        ShareCard(summary: summary, format: format, showsRecords: showsRecords, showsStreak: showsStreak, showsLifts: showsLifts)
            .aspectRatio(format.aspect, contentMode: .fit)
    }

    private func chip(_ title: String, _ on: Binding<Bool>) -> some View {
        Button { on.wrappedValue.toggle() } label: {
            Text(title).font(.footnote.weight(.semibold))
                .foregroundStyle(on.wrappedValue ? Sprint.coralInk : Color.white)
                .padding(.horizontal, Space.g3)
                .frame(height: 32)
                .background(on.wrappedValue ? Sprint.coral : Sprint.s2, in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on.wrappedValue ? .isSelected : [])
    }

    /// Renders the card at 1080 px wide.
    private func render() {
        let width: CGFloat = 360
        let content = ShareCard(summary: summary, format: format, showsRecords: showsRecords, showsStreak: showsStreak, showsLifts: showsLifts)
            .frame(width: width, height: width / format.aspect)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 3
        renderer.isOpaque = format != .sticker
        if let ui = renderer.uiImage { rendered = Image(uiImage: ui) }
    }
}

/// The card itself, drawn the same on screen and in the exported image.
struct ShareCard: View {
    let summary: ShareCardView.Summary
    let format: ShareCardView.Format
    let showsRecords: Bool
    let showsStreak: Bool
    let showsLifts: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: format == .story ? 14 : 10) {
            HStack {
                Text("BR\(Text("UU").foregroundStyle(Sprint.coral))T")
                    .font(.display(16, .black))
                Spacer()
                Text(summary.date).font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
            }
            if format == .story { Spacer(minLength: 0) }
            VStack(alignment: .leading, spacing: 2) {
                Caps(text: "Workout complete", color: Sprint.green)
                Text(summary.workout)
                    .font(.display(format == .story ? 44 : 34, .black))
                    .textCase(.uppercase)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                if !summary.muscles.isEmpty {
                    Text(summary.muscles).font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(summary.volume).font(.display(format == .story ? 56 : 40, .heavy)).monospacedDigit()
                Text("lb lifted").font(.caption.weight(.semibold)).foregroundStyle(Sprint.muted)
            }
            HStack(spacing: Space.g4) {
                fact(summary.time, "time")
                fact("\(summary.lifts) of \(summary.liftsPlanned)", "lifts")
                fact("\(summary.sets)", "sets")
            }
            if showsRecords && !summary.records.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        GoldPlateView(compact: true).frame(width: 24)
                        Text("\(summary.records.count) \(summary.records.count == 1 ? "record" : "records")")
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(Sprint.gold)
                    }
                    ForEach(Array(summary.records.prefix(3).enumerated()), id: \.offset) { _, r in
                        HStack {
                            Text(r.0).font(.footnote.weight(.semibold)).lineLimit(1)
                            Spacer()
                            // The set is a weight: shown only with Lifts on.
                            if showsLifts {
                                Text(r.1).font(.footnote.weight(.heavy)).foregroundStyle(Sprint.gold).monospacedDigit()
                            }
                        }
                    }
                }
            }
            if showsLifts {
                VStack(spacing: 3) {
                    ForEach(Array(summary.liftLines.enumerated()), id: \.offset) { _, l in
                        HStack {
                            Text(l.0).font(.caption.weight(.medium)).foregroundStyle(Sprint.muted)
                            Spacer()
                            Text(l.1).font(.caption.weight(.bold)).monospacedDigit()
                        }
                    }
                }
            }
            if showsStreak {
                HStack(spacing: 6) {
                    // One dot per workout the week asks for, filled for each one done.
                    ForEach(0..<max(1, summary.weekTarget), id: \.self) { i in
                        Circle().fill(i < summary.weekDone ? Sprint.green : Sprint.s3).frame(width: 8, height: 8)
                    }
                    if summary.streak > 0 {
                        Text("\(Text("\(summary.streak)").fontWeight(.heavy))-week streak").font(.footnote.weight(.medium))
                    } else {
                        Text("\(Text("\(summary.weekDone)").fontWeight(.heavy)) of \(summary.weekTarget) this week").font(.footnote.weight(.medium))
                    }
                }
            }
            if format != .story { Spacer(minLength: 0) }
        }
        .foregroundStyle(Color.white)
        .padding(format == .story ? 24 : 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            // Flat, like every card in the app: no orb, blur or glow.
            if format != .sticker { Sprint.s1 }
        }
        .clipShape(.rect(cornerRadius: format == .sticker ? 0 : 22, style: .continuous))
    }

    private func fact(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(.display(20, .heavy)).monospacedDigit()
            Text(label).font(.caption2.weight(.semibold)).foregroundStyle(Sprint.muted)
        }
    }
}
