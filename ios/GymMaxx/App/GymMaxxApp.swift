import SwiftUI

@main
struct GymMaxxApp: App {
    @State private var session = WorkoutSession()
    @AppStorage("onboarded") private var onboarded = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var received: SharedRoutine?

    var body: some Scene {
        WindowGroup {
            Group {
                if onboarded {
                    RootView()
                        .transition(.opacity)
                } else {
                    FirstRunView { withAnimation(Motion.calm) { onboarded = true } }
                        .transition(.opacity)
                }
            }
            .environment(session)
            .preferredColorScheme(.dark)
            .tint(Sprint.coral)
            // UI tests: nothing animates, so queries never wait on motion.
            .transaction { if Motion.uiTesting { $0.disablesAnimations = true } }
            .onOpenURL { url in
                // bruut://start from the Today widget; shared routines otherwise.
                if url.scheme == "bruut", url.host == "start" {
                    if onboarded { session.start() }
                } else {
                    received = SharedRoutine(url: url)
                }
            }
            .task {
                WidgetSync.connect(session)
                await Recovery.shared.refresh()
                WidgetSync.publish(session)
            }
            .sheet(item: $received) { ReceivedRoutineView(routine: $0) }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .background: RestAlerts.shared.appMovedToBackground()
                case .active:
                    RestAlerts.shared.appCameBack()
                    WidgetSync.publish(session)
                default: break
                }
            }
        }
    }
}

enum AppTab: Hashable { case home, train, eat, health }

struct RootView: View {
    @Environment(WorkoutSession.self) private var session
    @State private var tab: AppTab = .home
    @State private var homePath = NavigationPath()
    @State private var trainPath = NavigationPath()
    @State private var eatPath = NavigationPath()
    @State private var healthPath = NavigationPath()

    var body: some View {
        @Bindable var session = session
        TabView(selection: $tab) {
            Tab("Home", systemImage: "house.fill", value: AppTab.home) {
                stack($homePath) { HomeView(path: $homePath) }
            }
            Tab("Train", systemImage: "dumbbell.fill", value: AppTab.train) {
                stack($trainPath) { TrainView(path: $trainPath) }
            }
            Tab("Eat", systemImage: "fork.knife", value: AppTab.eat) {
                stack($eatPath) { EatView() }
            }
            Tab("Health", systemImage: "heart.text.square.fill", value: AppTab.health) {
                stack($healthPath) { HealthView() }
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory { WorkoutAccessory() }
        .sensoryFeedback(.selection, trigger: tab)
        .fullScreenCover(isPresented: $session.showsLogger) { LoggerView() }
        .fullScreenCover(isPresented: $session.showsDone) { DoneView() }
    }

    private func stack<Content: View>(_ path: Binding<NavigationPath>, @ViewBuilder _ content: () -> Content) -> some View {
        NavigationStack(path: path) {
            content()
                .toolbarVisibility(.hidden, for: .navigationBar)
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .profile: ProfileView()
                    case .workout: WorkoutPreview()
                    case .programs: ProgramPickerView()
                    case .together: TrainTogetherView()
                    }
                }
        }
    }
}

/// Rides above the glass tab bar. A workout in progress is one tap away from
/// every tab, with the rest countdown showing; otherwise it offers today's workout.
private struct WorkoutAccessory: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    var body: some View {
        HStack(spacing: Space.g3) {
            Image(systemName: session.isResting ? "timer" : "dumbbell.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Sprint.coral)
                .symbolEffect(.pulse, isActive: session.isResting && !Motion.uiTesting)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.subheadline.weight(.semibold)).lineLimit(1)
                if placement != .inline { subtitle.font(.caption).foregroundStyle(Sprint.muted).lineLimit(1) }
            }
            Spacer(minLength: 0)
            if session.isActive {
                if let end = session.restEndsAt, end > .now {
                    Countdown(start: .now, end: end)
                        .font(.display(20, .heavy)).monospacedDigit()
                        .foregroundStyle(Sprint.coral)
                        .frame(width: 52, alignment: .trailing)
                }
            } else {
                Button("Start", systemImage: "play.fill") { session.start() }
                    .labelStyle(.iconOnly)
                    .font(.system(size: 15, weight: .bold))
                    .accessibilityIdentifier("accessoryStart")
            }
        }
        .padding(.horizontal, Space.g4)
        .contentShape(.rect)
        .onTapGesture { if session.isActive { session.showsLogger = true } }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("workoutAccessory")
    }

    private var title: String {
        guard session.isActive else { return Mock.workoutName }
        let sets = session.currentSets
        let next = min((sets.firstIndex { !$0.done } ?? sets.count - 1) + 1, sets.count)
        return "\(session.lift.name) · set \(next) of \(sets.count)"
    }

    @ViewBuilder private var subtitle: some View {
        if session.isActive, session.startedAt != nil {
            HStack(spacing: 4) { Text(Mock.workoutName); Text("·"); WorkoutClock(); if session.isPaused { Text("· paused") } }
        } else {
            Text("6 lifts · about 58 min")
        }
    }
}
