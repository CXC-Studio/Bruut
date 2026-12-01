import SwiftUI

/// You: streak, calendar, what you're working toward, badges, settings.
/// Opens from the avatar on every tab.
struct ProfileView: View {
    @State private var badge: Mock.Badge?
    @AppStorage(CoachVoice.storageKey) private var voice = CoachVoice.plain.rawValue
    @AppStorage("userName") private var name = ""
    @AppStorage("start-bench") private var bench = 205
    @AppStorage("daysPerWeek") private var days = 4
    @State private var store = Store.shared
    @State private var paywall = false

    /// The onboarding goal: five-rep max to a one-rep estimate, then about 8%.
    private var benchNow: Int { Int((Double(bench) * 1.13).rounded()) }
    private var benchGoal: Int { Int((Double(benchNow) * 1.08 / 5).rounded(.up)) * 5 }

    private var streak: TrainingLog.Summary { TrainingLog.summary() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g6) {
                HStack(spacing: Space.g4) {
                    Avatar(size: 64)
                    VStack(alignment: .leading, spacing: Space.g1) {
                        Text(name.isEmpty ? "You" : name).tL()
                        Text("Lifting since Oct 2026 · \(store.isPro ? "Pro" : "Free")").tSub()
                    }
                }

                HStack(spacing: Space.g2) {
                    tile("\(max(TrainingLog.sessionCount, 0))", "Workouts")
                    tile("\(streak.streak)", "Week streak")
                    tile("9", "Records", gold: true)
                }

                if !store.isPro {
                    Button { paywall = true } label: {
                        HStack(spacing: Space.g3) {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Sprint.coralInk)
                                .frame(width: 32, height: 32)
                                .background(Sprint.coral, in: .circle)
                            TitleSub(title: "Try Bruut Pro free for \(Store.trialDays) days", sub: "Adapt picks today's weight from your recovery.")
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
                        }
                        .panel()
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("profileTryPro")
                }

                VStack(alignment: .leading, spacing: Space.g1) {
                    SectionHead(title: "Goals")
                    goal("Bench \(benchGoal)", "\(benchNow) now. On pace at 5 lb every 3 weeks.", min(1, Double(benchNow) / Double(max(1, benchGoal))), divider: true)
                    goal("\(days) workouts a week", "\(streak.current?.sessions ?? 0) of \(days) this week.", min(1, Double(streak.current?.sessions ?? 0) / Double(max(1, days))), divider: false)
                }

                VStack(alignment: .leading, spacing: Space.g2) {
                    Label {
                        Text(streak.freezes == 0 ? "Four weeks on target earns a snowflake, which covers a missed week. They're never for sale." : "\(streak.freezes == 1 ? "One snowflake" : "Two snowflakes") saved. A missed week uses one, so the streak keeps going.")
                    } icon: {
                        Image(systemName: "snowflake").foregroundStyle(Sprint.coral)
                    }
                    .tSub()
                }

                calendar

                VStack(alignment: .leading, spacing: Space.g3) {
                    SectionHead(title: "Earned")
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.g3), count: 3), spacing: Space.g4) {
                        ForEach(Mock.badges) { b in
                            Button { badge = b } label: {
                                VStack(spacing: Space.g1) {
                                    Medal(badge: b, size: 64)
                                    Text(b.name).font(.caption.weight(.semibold)).foregroundStyle(.white).lineLimit(1)
                                    Text(b.note).tCap().lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("badge-\(b.name)")
                        }
                    }
                }

                VStack(spacing: 0) {
                    NavigationLink { CoachVoiceView() } label: {
                        Row {
                            Text("Coach voice").tTitle()
                        } trailing: {
                            HStack(spacing: Space.g2) {
                                Text(voice).tSub()
                                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("coachVoice")
                    NavigationLink { EquipmentSettingsView() } label: {
                        Row {
                            Text("Equipment").tTitle()
                        } trailing: {
                            HStack(spacing: Space.g2) {
                                Text("Bar, plates, dumbbells").tSub()
                                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("equipmentSettings")
                    NavigationLink { SettingsView() } label: {
                        Row(divider: false) {
                            Text("Settings").tTitle()
                        } trailing: {
                            HStack(spacing: Space.g2) {
                                Text("Units, rest, alerts, data").tSub()
                                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("openSettings")
                }
            }
            .sprintScreen()
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { SettingsView() } label: { Image(systemName: "gearshape") }
                    .accessibilityLabel("Settings")
            }
        }
        .sheet(item: $badge) { BadgeSheet(badge: $0) }
        .fullScreenCover(isPresented: $paywall) {
            PaywallView(onClose: { paywall = false }, onBought: { paywall = false })
        }
    }

    private func tile(_ value: String, _ label: String, gold: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).nM().foregroundStyle(gold ? Sprint.gold : .white)
            Text(label).tCap()
        }
        .padding(Space.g3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Sprint.s1, in: .rect(cornerRadius: Radius.control, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var calendar: some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            HStack {
                Text("Last 5 weeks").tTitle()
                Spacer()
                Text("19 workouts · 4 records").tCap()
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                ForEach(Array(Mock.calendar.enumerated()), id: \.offset) { _, c in
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill([Sprint.s1, Sprint.coral.opacity(0.45), Sprint.coral, Sprint.gold][c])
                        .aspectRatio(1, contentMode: .fit)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Workout calendar, last 5 weeks: 19 workouts, 4 records")
            HStack(spacing: Space.g3) {
                legend(Sprint.coral, "Trained"); legend(Sprint.gold, "Record"); legend(Sprint.s1, "Rest")
            }
        }
    }

    private func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 4) { RoundedRectangle(cornerRadius: 3).fill(c).frame(width: 9, height: 9); Text(t) }.tCap()
    }

    private func goal(_ t: String, _ s: String, _ p: Double, divider: Bool) -> some View {
        VStack(spacing: Space.g2) {
            HStack { TitleSub(title: t, sub: s); Spacer(); Text("\(Int((p * 100).rounded()))%").tCap() }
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

/// Hexagon badge. Gold only for records.
struct Medal: View {
    let badge: Mock.Badge
    var size: CGFloat = 64
    private var tone: Color { badge.locked ? Sprint.faint : badge.gold ? Sprint.gold : Sprint.coral }

    var body: some View {
        ZStack {
            Hexagon().fill(badge.locked ? Color.clear : tone.opacity(0.18))
            Hexagon().stroke(tone, style: StrokeStyle(lineWidth: 2.5, dash: badge.locked ? [4, 4] : []))
            Text(badge.mark).font(.display(size * 0.32, .black)).foregroundStyle(tone)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct Hexagon: Shape {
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
    let badge: Mock.Badge
    @Environment(\.dismiss) private var dismiss
    @State private var appeared = Motion.uiTesting

    var body: some View {
        VStack(spacing: Space.g3) {
            Medal(badge: badge, size: 96)
                .scaleEffect(appeared ? 1 : 0.6)
                .opacity(appeared ? 1 : 0)
                .padding(.vertical, Space.g4)
            Text(badge.name).tL()
            Text(badge.note).tSub()
            Text(badge.detail).font(.subheadline).multilineTextAlignment(.center).frame(maxWidth: 280)
            Spacer(minLength: 0)
            HStack(spacing: Space.g3) {
                Button("Close") { dismiss() }.buttonStyle(.sprint(.secondary, .medium)).frame(maxWidth: .infinity)
                ShareLink(item: "\(badge.name) on Bruut") {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.sprint(.primary, .medium))
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, Space.g4)
        .padding(.top, Space.g6)
        .padding(.bottom, Space.g2)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .onAppear { withAnimation(Motion.celebrate) { appeared = true } }
    }
}

/// Plain or Raw, with the same five moments in each voice.
struct CoachVoiceView: View {
    @AppStorage(CoachVoice.storageKey) private var voice = CoachVoice.plain.rawValue
    @AppStorage("coachVoiceNotifications") private var rawNotifications = false

    private var current: CoachVoice { CoachVoice(rawValue: voice) ?? .plain }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g6) {
                VStack(alignment: .leading, spacing: Space.g2) {
                    Text("Coach voice").tXL()
                    Text("How Bruut talks to you in the app.").tSub()
                }
                VStack(alignment: .leading, spacing: Space.g2) {
                    Picker("Voice", selection: $voice) {
                        ForEach(CoachVoice.allCases) { Text($0.rawValue).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("voicePicker")
                    Text(current == .raw ? "Raw jokes about the situation, never about you. No swearing." : "Plain says what's next and nothing else.").tSub()
                }
                VStack(spacing: 0) {
                    ForEach(Array(CoachVoice.samples(current).enumerated()), id: \.offset) { i, m in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(m.0).tCap()
                            if current == .raw {
                                Text(m.1).font(.display(19, .heavy)).textCase(.uppercase)
                            } else {
                                Text(m.1).font(.subheadline.weight(.semibold))
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 10)
                        .overlay(alignment: .bottom) { if i < 4 { Rectangle().fill(Sprint.line).frame(height: 1) } }
                    }
                }
                .animation(Motion.calm, value: voice)
                Toggle(isOn: $rawNotifications) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Raw in notifications").tTitle()
                        Text("Off keeps your lock screen plain").tSub()
                    }
                }
                .tint(Sprint.coral)
                .disabled(current == .plain)
                Text("Nothing Raw ever goes on a share card.").tCap()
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
