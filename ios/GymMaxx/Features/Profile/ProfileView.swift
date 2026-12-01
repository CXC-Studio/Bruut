import SwiftUI

/// You: streak, calendar, what you're working toward, badges, settings.
/// Opens from the avatar on every tab.
struct ProfileView: View {
    @State private var badge: LiftBadge?
    @AppStorage(CoachVoice.storageKey) private var voice = CoachVoice.plain.rawValue
    @AppStorage("userName") private var name = ""
    @AppStorage("start-bench") private var bench = 205
    @AppStorage("daysPerWeek") private var days = 4
    @State private var store = Store.shared
    @State private var paywall = false

    /// The onboarding goal: five-rep max to a one-rep estimate, then about 8%.
    private var benchNow: Int {
        // The logged estimate where there is one, so Profile, Health and
        // Your numbers all quote the same bench max.
        let logged = MainLift.bench.estimated
        return logged > 0 ? logged : Int((Double(bench) * 1.13).rounded())
    }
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

                VStack(spacing: Space.g3) {
                    totals
                    monthlyRecap
                }

                maxesWall

                VStack(alignment: .leading, spacing: Space.g3) {
                    calendar
                    Label {
                        Text(streak.freezes == 0 ? "Four weeks on target earns a snowflake, which covers a missed week. They're never for sale." : "\(streak.freezes == 1 ? "One snowflake" : "Two snowflakes") saved. A missed week uses one, so the streak keeps going.")
                    } icon: {
                        Image(systemName: "snowflake").foregroundStyle(Sprint.coral)
                    }
                    .tSub()
                }

                VStack(alignment: .leading, spacing: Space.g1) {
                    SectionHead(title: "Goals")
                    goal("Bench \(benchGoal)", "\(benchNow) now. On pace at 5 lb every 3 weeks.", min(1, Double(benchNow) / Double(max(1, benchGoal))), divider: true)
                    goal("\(days) workouts a week", "\(streak.current?.sessions ?? 0) of \(days) this week.", min(1, Double(streak.current?.sessions ?? 0) / Double(max(1, days))), divider: false)
                }

                if !store.isPro {
                    Button { paywall = true } label: {
                        // A ticket, not another icon row: the trial length is
                        // the headline, torn off by a dashed seam.
                        HStack(spacing: 0) {
                            VStack(spacing: -2) {
                                Text("\(Store.trialDays)").font(.display(46, .heavy)).foregroundStyle(Sprint.coral)
                                Text("days free").tCap()
                            }
                            .frame(width: 84)
                            Line()
                                .stroke(Sprint.faint, style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                                .frame(width: 1)
                                .padding(.vertical, -Space.g2)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Bruut Pro").font(.display(20, .heavy)).textCase(.uppercase)
                                Text("Adapt picks today's weight from your recovery.").tSub()
                            }
                            .padding(.leading, Space.g4)
                            Spacer(minLength: Space.g2)
                            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
                        }
                        .panel()
                        .overlay(RoundedRectangle(cornerRadius: Radius.panel, style: .continuous).strokeBorder(Sprint.coral.opacity(0.35), lineWidth: 1))
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("Try Bruut Pro free for \(Store.trialDays) days. Adapt picks today's weight from your recovery.")
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("profileTryPro")
                }

                VStack(alignment: .leading, spacing: Space.g3) {
                    VStack(alignment: .leading, spacing: 2) {
                        SectionHead(title: "Badges")
                        Text("\(LiftBadge.earnedCount) of \(LiftBadge.all.count) earned").tSub()
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.g3), count: 3), spacing: Space.g5) {
                        ForEach(LiftBadge.all) { b in
                            Button { badge = b } label: {
                                VStack(spacing: Space.g1) {
                                    PlateBadge(badge: b, size: 64)
                                    Text(b.name).font(.caption.weight(.semibold))
                                        .foregroundStyle(b.locked ? Sprint.muted : .white)
                                        .multilineTextAlignment(.center)
                                        .lineLimit(2)
                                }
                                .frame(maxWidth: .infinity, alignment: .top)
                            }
                            .buttonStyle(.plain)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(b.locked ? "\(b.name), locked. \(b.toGo)" : "\(b.name), earned. \(b.earned ?? "")")
                            .accessibilityIdentifier("badge-\(b.id)")
                        }
                    }
                }

                VStack(spacing: 0) {
                    NavigationLink { YourNumbersView() } label: {
                        Row {
                            Text("Your numbers").tTitle()
                        } trailing: {
                            HStack(spacing: Space.g2) {
                                Text("Maintenance, targets, max").tSub()
                                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("yourNumbers")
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

    /// Lifetime totals as one band, not three boxes.
    private var totals: some View {
        HStack(spacing: 0) {
            total("\(max(TrainingLog.sessionCount, 0))", "Workouts")
            Rectangle().fill(Sprint.line).frame(width: 1, height: 40)
            total("\(streak.streak)", "Week streak")
            Rectangle().fill(Sprint.line).frame(width: 1, height: 40)
            total("\(TrainingLog.logs.reduce(0) { $0 + $1.records.count })", "Records", gold: TrainingLog.logs.contains { !$0.records.isEmpty })
        }
        .padding(.vertical, Space.g4)
        .background(Sprint.s1, in: .rect(cornerRadius: Radius.panel, style: .continuous))
    }

    /// The latest month's recap, one tap from the lifetime totals.
    private var monthlyRecap: some View {
        let m = MonthRecap.latest
        return NavigationLink { MonthlyRecapView() } label: {
            HStack(spacing: Space.g3) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Monthly recap").tCap()
                    Text(m.name).font(.display(22, .black)).textCase(.uppercase)
                }
                Spacer(minLength: Space.g2)
                VStack(alignment: .trailing, spacing: 0) {
                    Text("\(m.score)").font(.display(28, .black)).monospacedDigit()
                    Text(m.scoreLine).font(.caption.weight(.semibold)).foregroundStyle(Sprint.coral).lineLimit(1)
                }
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
            }
            .padding(.horizontal, Space.g4)
            .padding(.vertical, Space.g3)
            .background(alignment: .bottomTrailing) {
                ZStack(alignment: .bottomTrailing) {
                    RoundedRectangle(cornerRadius: Radius.panel, style: .continuous).fill(Sprint.s1)
                    CardGhost(icon: .record, size: 72)
                }
            }
            .clipShape(.rect(cornerRadius: Radius.panel, style: .continuous))
            .contentShape(.rect(cornerRadius: Radius.panel, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Monthly recap, \(m.name). Strength score \(m.score). \(m.scoreLine).")
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("monthlyRecap")
    }

    private func total(_ value: String, _ label: String, gold: Bool = false) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.display(34, .heavy)).monospacedDigit().foregroundStyle(gold ? Sprint.gold : .white)
            Text(label).tCap()
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    /// The four big lifts as a wall: what you'd tell someone who asks
    /// what you bench. Bench shows its goal under it.
    private var maxesWall: some View {
        VStack(alignment: .leading, spacing: Space.g3) {
            HStack {
                Text("Estimated maxes").tCap()
                Spacer()
                Text("lb").tCap()
            }
            Grid(horizontalSpacing: Space.g3, verticalSpacing: Space.g3) {
                GridRow { maxTile(.squat); maxTile(.bench) }
                GridRow { maxTile(.deadlift); maxTile(.press) }
            }
        }
    }

    private func maxTile(_ lift: MainLift) -> some View {
        let value = lift == .bench ? benchNow : lift.estimated
        return VStack(alignment: .leading, spacing: 2) {
            Text(lift.rawValue).tCap()
            Text("\(value)").font(.display(40, .black)).monospacedDigit()
            Text(lift == .bench ? "Goal \(benchGoal)" : lift.exercise).font(.caption.weight(.medium)).foregroundStyle(lift == .bench ? Sprint.coral : Sprint.faint)
        }
        .padding(Space.g4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Sprint.s1, in: .rect(cornerRadius: 18, style: .continuous))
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
    let badge: LiftBadge
    @Environment(\.dismiss) private var dismiss
    @State private var appeared = Motion.uiTesting

    var body: some View {
        VStack(spacing: Space.g3) {
            PlateBadge(badge: badge, size: 104, showsProgress: false)
                .scaleEffect(appeared ? 1 : 0.6)
                .rotationEffect(.degrees(appeared ? 0 : -40))
                .opacity(appeared ? 1 : 0)
                .padding(.vertical, Space.g4)
            Text(badge.name).tL().multilineTextAlignment(.center)
            Text(badge.locked ? badge.toGo : "Earned · \(badge.earned ?? "")").tSub()
            Text(badge.rule).font(.subheadline).multilineTextAlignment(.center).frame(maxWidth: 280)
            if badge.locked {
                Bar(value: badge.progress, height: 6).frame(maxWidth: 200)
            }
            Spacer(minLength: 0)
            HStack(spacing: Space.g3) {
                Button("Close") { dismiss() }.buttonStyle(.sprint(.secondary, .medium)).frame(maxWidth: .infinity)
                if !badge.locked {
                    ShareLink(item: "\(badge.name) on Bruut") {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(.sprint(.primary, .medium))
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.horizontal, Space.g4)
        .padding(.top, Space.g6)
        .padding(.bottom, Space.g2)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .onAppear {
            // Earned plates land with the record haptic; locked ones just show.
            if !badge.locked && !Motion.uiTesting { Feel.entered() }
            withAnimation(Motion.celebrate) { appeared = true }
        }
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


/// A vertical line through the middle of its frame, for the ticket seam.
private struct Line: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path(); p.move(to: CGPoint(x: rect.midX, y: rect.minY)); p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY)); return p
    }
}
