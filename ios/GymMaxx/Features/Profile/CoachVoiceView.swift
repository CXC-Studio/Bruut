import SwiftUI

/// Plain or Raw, with the same five moments in each voice. Pushed from
/// Profile's tools and from Settings. The picked voice's board gets a white
/// outline and a white check: picking is a state, never the primary.
struct CoachVoiceView: View {
    @AppStorage(CoachVoice.storageKey) private var voice = CoachVoice.plain.rawValue
    @AppStorage("coachVoiceNotifications") private var rawNotifications = false

    private var current: CoachVoice { CoachVoice(rawValue: voice) ?? .plain }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g3) {
                Text("How Bruut talks to you").tSub()
                    .padding(.horizontal, Space.g1)

                HStack(alignment: .top, spacing: Space.g3) {
                    ForEach(CoachVoice.allCases) { v in VoiceCard(voice: v, on: current == v) { pick(v) } }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("voicePicker")

                samples

                VStack(spacing: 0) {
                    Toggle(isOn: $rawNotifications) {
                        TitleSub(title: "Raw in notifications", sub: current == .plain ? "Pick Raw first" : "Off keeps your lock screen plain")
                    }
                    .tint(Sprint.done)
                    .disabled(current == .plain)
                    .padding(.horizontal, 14)
                    .padding(.vertical, Space.g3)
                }
                .boardCard()

                Label("Nothing Raw ever goes on a share card.", systemImage: "square.and.arrow.up")
                    .font(.caption).foregroundStyle(Sprint.faint)
                    .padding(.horizontal, Space.g1)
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .bruutBackground()
        .navigationTitle("Coach voice")
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func pick(_ v: CoachVoice) {
        guard current != v else { return }
        withAnimation(Motion.settle) { voice = v.rawValue }
        Feel.selection()
    }

    /// The five moments in the picked voice, one row each.
    private var samples: some View {
        let lines = CoachVoice.samples(current)
        return VStack(alignment: .leading, spacing: 0) {
            BoardHeader {
                Text("What you'll hear").boardTag().accessibilityAddTraits(.isHeader)
            } trailing: {
                Text(current.rawValue).boardTag(14).foregroundStyle(Sprint.muted)
            }
            ForEach(Array(lines.enumerated()), id: \.offset) { i, m in
                VStack(alignment: .leading, spacing: 4) {
                    Text(m.0).tCap()
                    if current == .raw {
                        Text(m.1).font(.displaySection).textCase(.uppercase)
                    } else {
                        Text(m.1).font(.subheadline.weight(.semibold))
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, Space.g3)
                .overlay(alignment: .bottom) {
                    if i < lines.count - 1 { BoardRule().padding(.leading, 14) }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .boardCard()
        .animation(Motion.glide, value: voice)
    }
}

/// A whole board per voice, with one line in that voice, so you pick by
/// hearing it. The picked one: white outline, white check.
private struct VoiceCard: View {
    let voice: CoachVoice
    let on: Bool
    let pick: () -> Void

    var body: some View {
        let line = CoachVoice.samples(voice).first?.1 ?? ""
        let shape = RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
        Button(action: pick) {
            VStack(alignment: .leading, spacing: Space.g3) {
                HStack(alignment: .center) {
                    Text(voice.rawValue)
                        .font(.displaySection)
                        .textCase(.uppercase)
                        .foregroundStyle(on ? Color.white : Sprint.muted)
                    Spacer(minLength: 0)
                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(on ? Color.white : Sprint.faint)
                        .contentTransition(.symbolEffect(.replace))
                        .accessibilityHidden(true)
                }
                Text(voice == .raw ? line.uppercased() : line)
                    .font(voice == .raw ? .display(15, .heavy) : .footnote.weight(.semibold))
                    .foregroundStyle(on ? Color.white : Sprint.muted)
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text(voice == .raw ? "Jokes, never at you" : "Just what's next")
                    .tCap()
                    .foregroundStyle(on ? Color.white : Sprint.faint)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 172, alignment: .topLeading)
            .boardCard()
            .overlay {
                if on { shape.strokeBorder(Color.white, lineWidth: 1.5).allowsHitTesting(false) }
            }
            .contentShape(shape)
        }
        .pressFeel()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("voice-\(voice.rawValue)")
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

private struct ProfileLessonLibrary: View {
    @AppStorage(ProfileLessons.key) private var read = 0
    @State private var open: Int?

    var body: some View {
        ScrollView {
            ProfilePanel(title: "Training basics") {
                ForEach(ProfileLessons.all) { lesson in
                    DisclosureGroup(isExpanded: Binding(get: { open == lesson.id }, set: { open = $0 ? lesson.id : nil })) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(lesson.explanation).font(.subheadline).foregroundStyle(Sprint.muted)
                            Button(lesson.read(in: read) ? "Close" : "Got it") {
                                read |= 1 << lesson.id
                                open = nil
                            }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Sprint.s2, in: .rect(cornerRadius: 14))
                            .accessibilityIdentifier("lessonRead-\(lesson.id)")
                        }.padding(.bottom, 12)
                    } label: {
                        HStack {
                            Text(lesson.title).font(.subheadline.weight(.semibold))
                            if lesson.read(in: read) {
                                Image(systemName: "checkmark").foregroundStyle(Sprint.green).accessibilityLabel("Read")
                            }
                        }.frame(minHeight: 52)
                    }.accessibilityIdentifier("lesson-\(lesson.id)")
                    Divider()
                }
            }.padding(16)
        }
        .tint(.white)
        .background(ProfileStyle.page.ignoresSafeArea())
        .navigationTitle("Lessons")
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
    }
}
