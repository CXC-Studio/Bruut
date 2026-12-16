import SwiftUI

/// Plain or Raw, with the same moments in each voice (Workout, Coach, Hear
/// both voices). The picked voice's card gets a white outline and a check:
/// picking is a state, never the primary.
struct CoachVoiceView: View {
    @AppStorage(CoachVoice.storageKey) private var voice = CoachVoice.plain.rawValue
    @AppStorage(NotificationPlanner.rawKey) private var rawNotifications = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var current: CoachVoice { CoachVoice(rawValue: voice) ?? .plain }

    var body: some View {
        PrfPage(title: "Coach voice", id: "coachVoicePage") {
            PrfTitle(label: "How Bruut talks to you", title: "Coach voice")
            PrfVoiceCards(current: current, pick: pick)
                .padding(.top, 16)
            PrfVoiceSamples(voice: current)
            PrfSection(title: "Notifications")
            PrfSwitchRow(title: "Raw on the Lock Screen", isOn: $rawNotifications,
                         enabled: current == .raw, last: true, id: "voiceRawNotifications")
            PrfNote(text: current == .raw ? "Nothing Raw goes on a share card" : "Pick Raw first")
        }
        .onChange(of: rawNotifications) { Task { await NotificationPlanner.refreshRecurring() } }
    }

    private func pick(_ v: CoachVoice) {
        guard current != v else { return }
        Feel.selection()
        withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) { voice = v.rawValue }
        Task { await NotificationPlanner.refreshRecurring() }
    }
}

/// The two voices side by side, each with one line in that voice, so you
/// pick by hearing it. Stacked at the accessibility sizes.
private struct PrfVoiceCards: View {
    let current: CoachVoice
    let pick: (CoachVoice) -> Void
    @Environment(\.prfMetrics) private var m
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12))
                                              : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        layout {
            ForEach(CoachVoice.allCases) { v in
                PrfVoiceCard(voice: v, on: current == v) { pick(v) }
            }
        }
        .padding(.horizontal, m.gutter)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("voicePicker")
    }
}

private struct PrfVoiceCard: View {
    let voice: CoachVoice
    let on: Bool
    let pick: () -> Void
    @Environment(\.prfMetrics) private var m
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let line = CoachVoice.samples(voice).first?.1 ?? ""
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        Button(action: pick) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center) {
                    Text(voice.rawValue)
                        .font(BruutFont.wide(17, type))
                        .foregroundStyle(on ? BruutColor.text : BruutColor.grey1)
                    Spacer(minLength: 0)
                    BruutGlyphView(glyph: .check, size: 16, color: BruutColor.text)
                        .opacity(on ? 1 : 0)
                }
                Text(voice == .raw ? line.uppercased() : line)
                    .font(voice == .raw ? BruutFont.wide(13, type) : BruutFont.text(15, .semibold, type))
                    .foregroundStyle(on ? BruutColor.text : BruutColor.grey1)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text(voice == .raw ? "Jokes, never at you" : "Just what’s next")
                    .font(BruutFont.text(13, .medium, type))
                    .foregroundStyle(BruutColor.grey2)
            }
            .padding(m.pad)
            .frame(maxWidth: .infinity, minHeight: 164, alignment: .topLeading)
            .background(shape.fill(BruutColor.surface))
            .overlay { shape.strokeBorder(on ? BruutColor.text : BruutColor.rim, lineWidth: on ? 1.5 : 1) }
            .contentShape(shape)
        }
        .buttonStyle(PrfPress())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("voice-\(voice.rawValue)")
    }
}

/// The moments in the picked voice, one row each.
private struct PrfVoiceSamples: View {
    let voice: CoachVoice
    @Environment(\.prfMetrics) private var m
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let lines = CoachVoice.samples(voice)
        VStack(alignment: .leading, spacing: 0) {
            PrfSection(title: "What you’ll hear", note: voice.rawValue)
            ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                VStack(alignment: .leading, spacing: 3) {
                    Text(line.0)
                        .font(BruutFont.text(13, .medium, type))
                        .foregroundStyle(BruutColor.grey2)
                    Text(voice == .raw ? line.1.uppercased() : line.1)
                        .font(voice == .raw ? BruutFont.wide(15, type) : BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .contentTransition(.opacity)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 10)
                .overlay(alignment: .bottom) { if i < lines.count - 1 { PrfHair() } }
                .padding(.horizontal, m.gutter)
                .accessibilityElement(children: .combine)
            }
        }
        .animation(BruutSpring.pick(BruutSpring.fade, reduceMotion: reduceMotion), value: voice)
    }
}

struct ProfileLessonTiles: View {
    let streak: Int
    @AppStorage(ProfileLessons.key) private var read = 0
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let lessons = ProfileLessons.all
        let count = lessons.filter { $0.read(in: read) }.count
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        layout {
            NavigationLink {
                ProfileLessonLibrary()
            } label: {
                ProfilePanel(title: "Lessons") {
                    Text("\(count) of \(lessons.count)").font(ProfileStyle.metric)
                    HStack(spacing: 3) {
                        ForEach(lessons) { item in Circle().fill(item.read(in: read) ? Sprint.green : Sprint.s3) }
                    }.frame(height: 10).padding(.vertical, 8).accessibilityHidden(true)
                    Text(count == lessons.count ? "Read again" : "\(lessons.count - count) left to read").font(.caption).foregroundStyle(Sprint.muted)
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("profileLessons")
            ProfilePanel(title: "Streak") {
                Text(streak == 1 ? "1 week" : "\(streak) weeks").font(ProfileStyle.metric)
                HStack(spacing: 3) {
                    ForEach(0..<14, id: \.self) { n in
                        RoundedRectangle(cornerRadius: 2).fill(n < streak ? Sprint.green : Sprint.s3)
                    }
                }.frame(height: 10).padding(.vertical, 8).accessibilityHidden(true)
                Text("Weekly training").font(.caption).foregroundStyle(Sprint.muted)
            }
        }
    }
}

/// The coach's lessons (Workout, Coach, Lessons): each opens in place; only
/// "Got it" counts it as read.
struct ProfileLessonLibrary: View {
    @AppStorage(ProfileLessons.key) private var read = 0
    @State private var open: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let lessons = ProfileLessons.all
        let count = lessons.filter { $0.read(in: read) }.count
        PrfPage(title: "Lessons", id: "lessonsPage") {
            PrfTitle(label: "\(count) of \(lessons.count) read", title: "Lessons")
            VStack(spacing: 0) {
                ForEach(lessons) { lesson in
                    PrfLessonRow(lesson: lesson, done: lesson.read(in: read), open: open == lesson.id,
                                 last: lesson.id == lessons.last?.id) {
                        withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) {
                            open = open == lesson.id ? nil : lesson.id
                        }
                    } gotIt: {
                        if !lesson.read(in: read) { Feel.success() }
                        read |= 1 << lesson.id
                        withAnimation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)) { open = nil }
                    }
                }
            }
            .padding(.top, 12)
        }
    }
}

private struct PrfLessonRow: View {
    let lesson: ProfileLessons.Lesson
    let done: Bool
    let open: Bool
    let last: Bool
    let toggle: () -> Void
    let gotIt: () -> Void
    @Environment(\.prfMetrics) private var m
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: toggle) {
                HStack(spacing: 12) {
                    Text(lesson.title)
                        .font(BruutFont.text(15, .semibold, type))
                        .foregroundStyle(BruutColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    if done {
                        BruutGlyphView(glyph: .check, size: 16, color: BruutColor.grey1)
                            .accessibilityHidden(true)
                    }
                    BruutGlyphView(glyph: .chevron, size: 11, color: BruutColor.grey3)
                        .rotationEffect(.degrees(open ? 90 : 0))
                }
                .padding(.vertical, 6)
                .frame(minHeight: m.row1)
                .contentShape(.rect)
            }
            .buttonStyle(PrfPress())
            .accessibilityValue(done ? "Read" : "")
            .accessibilityAddTraits(open ? .isSelected : [])
            .accessibilityIdentifier("lesson-\(lesson.id)")
            if open {
                VStack(alignment: .leading, spacing: 12) {
                    Text(lesson.explanation)
                        .font(BruutFont.text(15, .medium, type))
                        .foregroundStyle(BruutColor.grey1)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(action: gotIt) {
                        Text(done ? "Close" : "Got it")
                            .font(BruutFont.text(15, .semibold, type))
                            .foregroundStyle(BruutColor.text)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Capsule().fill(BruutColor.raised))
                            .overlay { Capsule().strokeBorder(BruutColor.rim2, lineWidth: 1) }
                            .contentShape(.capsule)
                    }
                    .buttonStyle(PrfPress())
                    .accessibilityIdentifier("lessonRead-\(lesson.id)")
                }
                .padding(.bottom, 14)
                .transition(.opacity)
            }
        }
        .overlay(alignment: .bottom) { if !last { PrfHair() } }
        .padding(.horizontal, m.gutter)
    }
}
