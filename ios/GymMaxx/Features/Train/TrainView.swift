import SwiftUI

struct TrainView: View {
    @Binding var path: NavigationPath

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g6) {
                ScreenHeader(small: "Push Pull Legs · week 4 of 8", title: "Train")

                HStack(spacing: Space.g1) {
                    ForEach(0..<8, id: \.self) { i in
                        Capsule().fill(i < 3 ? Sprint.coral : i == 3 ? Sprint.coral.opacity(0.5) : Sprint.s2)
                            .frame(height: 6)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("Program progress: week 4 of 8")

                VStack(spacing: 0) {
                    ForEach(Array(Mock.program.enumerated()), id: \.element.id) { i, day in
                        programRow(day, last: i == Mock.program.count - 1)
                    }
                }

                VStack(alignment: .leading, spacing: Space.g2) {
                    SectionHead(title: "Records", link: "All lifts")
                    VStack(spacing: 0) {
                        ForEach(Array(Mock.records.enumerated()), id: \.element.id) { i, r in
                            Row(divider: i < Mock.records.count - 1) {
                                TitleSub(title: r.lift, sub: "Heaviest single · \(r.when)")
                            } trailing: {
                                VStack(alignment: .trailing, spacing: 2) {
                                    HStack(alignment: .firstTextBaseline, spacing: 3) { Text("\(r.weight)").nM(); UnitText("lb") }
                                    Text("+\(r.gain) lb").font(.caption.weight(.semibold)).foregroundStyle(Sprint.green)
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
            .sprintScreen()
            .padding(.top, Space.g2)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
    }

    @ViewBuilder private func programRow(_ day: Mock.ProgramDay, last: Bool) -> some View {
        Row(divider: !last) {
            HStack(spacing: Space.g4) {
                Text(day.day).font(.footnote.weight(.semibold)).foregroundStyle(Sprint.muted).frame(width: 34, alignment: .leading)
                Text(day.name).font(.display(22, .heavy)).textCase(.uppercase)
                    .foregroundStyle(day.state == .past ? Sprint.muted : Color.white)
            }
        } trailing: {
            switch day.state {
            case .past:
                Label(day.note, systemImage: "checkmark").labelStyle(.titleAndIcon)
                    .font(.footnote.weight(.medium)).foregroundStyle(Sprint.muted)
            case .today:
                Button("Start") { path.append(Route.workout) }
                    .buttonStyle(.sprint(.primary, .small))
                    .accessibilityIdentifier("trainStart")
            case .upcoming:
                Text(day.note).tSub()
            }
        }
        .padding(.horizontal, day.state == .today ? Space.g3 : 0)
        .background(day.state == .today ? Sprint.s1 : Color.clear, in: .rect(cornerRadius: Radius.control, style: .continuous))
    }
}

/// Today's lifts before you start. Tap a lift for its history and how to.
struct WorkoutPreview: View {
    @Environment(WorkoutSession.self) private var session
    @State private var detail: Lift?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g6) {
                VStack(alignment: .leading, spacing: Space.g2) {
                    Text(Mock.workoutName).tXL()
                    Text("Week 4 · 6 lifts · about 58 min · chest, shoulders, triceps").tSub()
                }
                VStack(spacing: 0) {
                    ForEach(Array(session.lifts.enumerated()), id: \.element.id) { i, lift in
                        Button { detail = lift } label: {
                            Row(divider: i < session.lifts.count - 1) {
                                TitleSub(title: lift.name, sub: lift.lastLine)
                            } trailing: {
                                HStack(spacing: Space.g2) {
                                    Text(lift.target).font(.display(20, .heavy)).monospacedDigit()
                                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Sprint.faint)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("lift-\(lift.id)")
                    }
                }
            }
            .sprintScreen()
            .padding(.bottom, 96)
        }
        .scrollIndicators(.hidden)
        .background(Sprint.bg)
        .safeAreaInset(edge: .bottom) {
            Button(session.isActive ? "Back to workout" : "Start push day") { session.start() }
                .buttonStyle(.sprint())
                .shadow(color: .black.opacity(0.5), radius: 12, y: 8)
                .padding(.horizontal, Space.g3)
                .padding(.bottom, Space.g2)
                .accessibilityIdentifier("previewStart")
        }
        .sheet(item: $detail) { lift in
            LiftDetailSheet(lift: lift, footer: "Close")
        }
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
    }
}
