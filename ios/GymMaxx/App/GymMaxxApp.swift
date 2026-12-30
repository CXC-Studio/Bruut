import SwiftUI
import UserNotifications
import Combine

@main
struct GymMaxxApp: App {
    /// Health's step observer, set up as the app launches (StepsWake).
    @UIApplicationDelegateAdaptor(BruutAppDelegate.self) private var appDelegate
    /// The unit tests run inside the app. Then it shows nothing and starts
    /// nothing: no onboarding, Health, notifications or widgets.
    #if DEBUG || targetEnvironment(simulator)
    static let hostsUnitTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    #else
    static let hostsUnitTests = false
    #endif

    init() {
        #if DEBUG
        // Dedicated UI simulator only. Do not change anyone's workout data.
        let args = ProcessInfo.processInfo.arguments
        #if targetEnvironment(simulator)
        // The preview's -programDone must match the stored cursor checked by
        // Start. Seed only the two explicit UI walks in a private test suite.
        if args.contains("-uiTesting"), args.contains("-seedProgramRun"),
           let program = TodayWorkout.chosenProgram,
           let done = Int(UserDefaults.standard.string(forKey: "programDone") ?? ""), done == 1,
           let scratch = UserDefaults(suiteName: "bruut.ui.program." + UUID().uuidString) {
            ProgramRun.defaults = scratch
            scratch.set(program.name, forKey: ProgramRun.selectionKey)
            let run = ProgramProgress(program: program.id, done: done, perWeek: ProgramRun.perWeek(program),
                                      started: Date.now.addingTimeInterval(-86_400))
            ProgramRun.save(run)
        }
        #endif
        if args.contains("-uiTesting") && args.contains("-testAccess") && args.contains("-chooseMode") {
            TrainingMode.store?.removeObject(forKey: TrainingMode.key)
        }
        #endif
        // A pending Start belongs to the live payoff only. Never launch a
        // workout from a stale preference after a cold start or restore.
        if !Self.hostsUnitTests, !Motion.uiTesting, TrainingMode.canTrain { ProOffer.clear() }
    }

    /// The weight unit, once per install: a phone that has already been
    /// through onboarding stays on pounds (everything it showed was in
    /// pounds); a new install starts on its region's unit (kilograms
    /// outside the US). Settings › Units changes it any time. The unit
    /// tests and the screenshot walk (-weightUnit) set their own.
    fileprivate static func settleUnit() {
        guard !hostsUnitTests else { return }
        if !Motion.uiTesting, !Units.isSet {
            Units.set(UserDefaults.standard.bool(forKey: "onboarded") ? .lb : WeightUnit.forRegion())
        }
        Units.mirror()
    }

    var body: some Scene {
        WindowGroup { TrainingRouter() }
    }
}

/// A journal may coexist with an older training log. Don't load that log on
/// a shared device until the user explicitly restores it. Fresh installs go
/// straight into setup without connecting anything.
private struct TrainingRouter: View {
    @AppStorage(TrainingMode.key, store: TrainingMode.store) private var mode = TrainingMode.choose.rawValue
    @State private var unlocked = UIApplication.shared.isProtectedDataAvailable
    @State private var retry = false
    @State private var unavailable = false

    private var launch: TrainingMode.Route {
        guard unlocked, !unavailable, let db = TrainingMode.store else { return .wait }
        if TrainingMode.canTrain { return .training }
        let stored = db.object(forKey: TrainingMode.key)
        if stored != nil && !(stored is String) { return .wait }
        let existing = !Motion.uiTesting && (UserDefaults.standard.bool(forKey: "onboarded") ||
            OnboardingRecovery.hasTraining(defaults: .standard, folder: .applicationSupportDirectory))
        return TrainingMode.launch(saved: mode, protectedData: unlocked, plans: TrainingMode.plansAvailable,
                                   existing: existing)
    }

    private func useLocalTraining() {
        guard UIApplication.shared.isProtectedDataAvailable, let db = TrainingMode.store,
              !TrainingMode.canTrain else { return }
        ProOffer.clear()
        // Older app-group previews must not surface again on a local install.
        if !Motion.uiTesting { ExternalAccess.clearTrainingSurfaces() }
        mode = TrainingMode.local.rawValue
        unavailable = db.string(forKey: TrainingMode.key) != TrainingMode.local.rawValue
    }

    var body: some View {
        Group {
            if GymMaxxApp.hostsUnitTests {
                Color.clear
            } else {
                switch launch {
                case .training:
                    TrainingRoot()
                case .initializeLocal:
                    ProgressView().task { useLocalTraining() }
                case .journal:
                    ManualTrainingView(standalone: true)
                case .reviewExisting:
                    LaunchNotice(title: "Workouts already on this iPhone",
                                 line: "If they are yours, open them and carry on. Quick log keeps single sets apart from them.") {
                        ObGo("Open my workouts", action: useLocalTraining)
                            .accessibilityIdentifier("restoreTraining")
                        QuickLogLink()
                    }
                case .wait:
                    LaunchNotice(title: "Can\u{2019}t open your workouts yet",
                                 line: "Unlock your iPhone, then try again.") {
                        ObGo("Try again") {
                            unlocked = UIApplication.shared.isProtectedDataAvailable
                            unavailable = false
                            retry.toggle()
                        }
                    }
                    .id(retry)
                }
            }
        }
        // Behind whatever is fading in: the launch screen's page, not the
        // window's black.
        .background(BruutColor.page.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataDidBecomeAvailableNotification)) { _ in
            unlocked = true
        }
    }
}

/// A page before training opens: a title and a line at the top, its buttons
/// at the foot, as onboarding's steps are laid out.
private struct LaunchNotice<Keys: View>: View {
    let title: String
    let line: String
    @ViewBuilder let keys: Keys
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    BruutLogoMark(width: 33)
                        .accessibilityHidden(true)
                        .padding(.bottom, 12)
                    Text.tight(title, -0.04 * 25)
                        .font(BruutFont.wide(25, type))
                        .foregroundStyle(BruutColor.text)
                        .minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                    Text(line)
                        .font(BruutFont.text(15, .medium, type))
                        .foregroundStyle(BruutColor.grey1)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 24)
            }
            .scrollBounceBehavior(.basedOnSize)
            VStack(spacing: 8) { keys }
                .padding(.bottom, 8)
        }
        .padding(.horizontal, 20)
        .background(BruutColor.page.ignoresSafeArea())
    }
}

/// SwiftUI may recreate the view value during a mode change. Give the
/// session one lifetime so draft recovery and remote-control registration
/// happen only once, even while enabling optional features.
@MainActor
private final class TrainingLifetime: ObservableObject {
    let session: WorkoutSession

    init() {
        if !Motion.uiTesting {
            OnboardingRecovery.prepareTraining(allowed: TrainingMode.canTrain,
                                               defaults: .standard, folder: .applicationSupportDirectory)
        }
        GymMaxxApp.settleUnit()
        session = WorkoutSession()
    }
}

private struct TrainingRoot: View {
    @AppStorage(TrainingMode.key, store: TrainingMode.store) private var access = TrainingMode.choose.rawValue
    @StateObject private var lifetime = TrainingLifetime()
    private var session: WorkoutSession { lifetime.session }
    @AppStorage("onboarded") private var onboarded = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var received: SharedRoutine?
    @State private var returning = false
    @State private var healthRefresh: Task<Void, Never>?
    // Remember which data was open across two rapid returns. A previous
    // refresh may have invalidated the old values but not finished reading.
    @State private var reloadBody = false
    @State private var reloadProfile = false
    @State private var reloadStepHistory = false
    /// Set when onboarding finishes. A launch argument like -onboarded NO
    /// outranks anything written to UserDefaults, so the stored flag alone
    /// can't end a UI test's first run.
    @State private var finishedFirstRun = false
    /// Cold start only (SplashPlan): a fresh process shows the splash once,
    /// a warm return, a deep link or a UI test skips it.
    @State private var splash = SplashStage.shared.live
    /// The splash after onboarding's payoff into the first Home.
    @State private var handoff = SplashClock.forcedHandoff

    private var stepWindowDeadline: Date? {
        guard scenePhase == .active, onboarded || finishedFirstRun,
              TrainingMode.canTrain, !Motion.uiTesting else { return nil }
        let steps = StepsStore.shared
        guard steps.adjustAfterLegs, let finish = steps.legFinish else { return nil }
        return finish.addingTimeInterval(StepAdjustment.window)
    }

    var body: some View {
        let deadline = stepWindowDeadline
        Group {
            if let page = WidgetGallery.page {
                // The screenshot walk's widget gallery (-uiTesting only).
                WidgetGalleryView(page: page)
            } else if onboarded || finishedFirstRun {
                RootView()
                    .transition(.opacity)
            } else {
                FirstRunView { _ in
                    // The payoff plays the splash into the first Home.
                    SplashStage.shared.live = true
                    handoff = true
                    splash = true
                    onboarded = true
                    finishedFirstRun = true
                }
                    .transition(.opacity)
            }
        }
        // Home is laid out and working under the splash from the first
        // frame; its pieces arrive as the splash ends (splashArrival).
        .overlay {
            if splash {
                // Its last frame is Home, so it just goes.
                SplashView(handoff: handoff) {
                    splash = false
                    handoff = false
                }
            }
        }
        .environment(session)
        .preferredColorScheme(.dark)
        // Selection is white, never red (red is the brand and the nav's
        // pill): back chevrons, ProgressView and alert buttons.
        // Toggles are the one exception: on is a neutral grey, so the white
        // knob still shows (BruutToggleStyle).
        .tint(.white)
        .toggleStyle(.bruut)
        // UI tests: nothing animates, so queries never wait on motion.
        .transaction { if Motion.uiTesting { $0.disablesAnimations = true } }
        .onOpenURL { splash = false; route($0) }
        .task(id: access) {
            guard TrainingMode.canTrain else { return }
            UNUserNotificationCenter.current().delegate = NotificationRouter.shared
            guard ExternalAccess.featuresOn else { return }
            NotificationRouter.shared.open = { route($0) }
            // Start Workout and the other App Intents that open the app.
            AppLinks.connect { screen in
                splash = false
                if let url = screen.url { route(url) }
            }
        }
        .task(id: (onboarded || finishedFirstRun) && access == TrainingMode.local.rawValue) {
            if !Motion.uiTesting, !ExternalAccess.featuresOn, onboarded || finishedFirstRun {
                StepsStore.shared.updateLegGoal(publish: false)
            }
        }
        .task(id: (onboarded || finishedFirstRun) && access == TrainingMode.coached.rawValue) {
            guard ExternalAccess.featuresOn, onboarded || finishedFirstRun else { return }
            await HealthAccess.shared.refresh()
            guard !Task.isCancelled, ExternalAccess.featuresOn else { return }
            StepsWake.start()
            if !StepsStore.shared.loaded { await StepsStore.shared.refresh() }
            // Chores wait until the splash and first frames have run:
            // nothing on screen needs them yet.
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled, ExternalAccess.featuresOn else { return }
            Feel.installNotificationSounds()
            // The reminder and next Monday's recap, with this week's
            // numbers, without a trip to Settings.
            if onboarded, !Motion.uiTesting { await NotificationPlanner.refreshRecurring() }
            guard !Task.isCancelled, ExternalAccess.featuresOn else { return }
            HomeWidgets.connect(session)
        }
        // A day can change while the user stays on this screen.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            guard scenePhase == .active, onboarded || finishedFirstRun,
                  TrainingMode.canTrain, !Motion.uiTesting else { return }
            WaterStore.shared.sceneDidBecomeActive()
            if ExternalAccess.featuresOn { refreshAfterBackground() }
            else { StepsStore.shared.updateLegGoal(publish: false) }
        }
        // A new reading is not required to expire a temporary goal.
        .task(id: deadline) {
            guard let deadline else { return }
            let delay = deadline.timeIntervalSinceNow
            if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
            guard !Task.isCancelled, TrainingMode.canTrain, deadline == stepWindowDeadline else { return }
            StepsStore.shared.updateLegGoal()
        }
        .onDisappear { healthRefresh?.cancel() }
        .sheet(item: $received) { ReceivedRoutineView(routine: $0).environment(session) }
        .onChange(of: scenePhase) { _, phase in
            guard TrainingMode.canTrain else { return }
            switch phase {
            // iOS can end the app from either; the workout in progress is on disk first.
            case .inactive: session.saveNow()
            case .background:
                session.saveNow()
                healthRefresh?.cancel()
                returning = true
                // A return soon after is warm: no splash (SplashPlan).
                SplashClock.noteLeft()
                RestAlerts.shared.appMovedToBackground()
                if onboarded || finishedFirstRun { HomeWidgets.refresh(session: session) }
            case .active:
                RestAlerts.shared.appCameBack()
                guard onboarded || finishedFirstRun else { return }
                if returning, !Motion.uiTesting {
                    if ExternalAccess.featuresOn { refreshAfterBackground() }
                    else { StepsStore.shared.updateLegGoal(publish: false) }
                }
                returning = false
                // The day may have rolled over, and Health access may
                // have changed in Settings, while the app was away.
                WaterStore.shared.sceneDidBecomeActive()
                HomeWidgets.refresh(session: session)
            default: break
            }
        }
    }

    /// Drop cached readings before publishing on a return from Settings.
    /// Recheck previously opened data without making permission requests.
    private func refreshAfterBackground() {
        reloadStepHistory = reloadStepHistory || StepHistory.shared.loaded
        reloadBody = reloadBody || BodyStore.shared.loaded
        reloadProfile = reloadProfile || BodyNumbers.shared.loaded
        StepHistory.shared.clearCachedReadings()
        StepsStore.shared.clearCachedReadings()
        BodyNumbers.shared.clearCachedReadings()
        BodyStore.shared.invalidateHealthReadings()
        BodyStore.shared.refreshHealthStatus()
        HealthAccess.shared.clearCachedReadings()
        healthRefresh = Task {
            await HealthAccess.shared.refresh()
            guard !Task.isCancelled, ExternalAccess.featuresOn else { return }
            await StepsStore.shared.refresh()
            guard !Task.isCancelled, ExternalAccess.featuresOn else { return }
            if reloadBody { await BodyStore.shared.refresh() }
            guard !Task.isCancelled, ExternalAccess.featuresOn else { return }
            if reloadProfile { await BodyNumbers.shared.refresh() }
            guard !Task.isCancelled, ExternalAccess.featuresOn else { return }
            if reloadStepHistory { await StepHistory.shared.load() }
            guard !Task.isCancelled, ExternalAccess.featuresOn else { return }
            reloadBody = false
            reloadProfile = false
            reloadStepHistory = false
        }
    }

    /// bruut://start from the Today widget and Start Workout, bruut://recap
    /// from the Monday notification, bruut://plan, calendar and water from
    /// the App Intents and widgets, and bruut://routine for a shared routine.
    private func route(_ url: URL) {
        guard ExternalAccess.featuresOn, onboarded || finishedFirstRun,
              url.scheme == "bruut" else { return }
        switch url.host {
        case "resume":
            // A stale surface can reveal only the currently open workout.
            // It cannot open a fresh session. One that was ended opens on
            // Save and Discard.
            if session.isActive, session.finishedAt == nil {
                session.showsLogger = true
            } else {
                AppNavigator.shared.request = .home
            }
        case "start":
            session.start()
        case "recap":
            session.showsRecap = true
        case "plan":
            AppNavigator.shared.request = .plan
        case "calendar": AppNavigator.shared.request = .calendar
        case "water": AppNavigator.shared.request = .water
        case "muscles": AppNavigator.shared.request = .muscles
        case "health": AppNavigator.shared.request = .healthHub
        case "steps", "sleep", "readiness", "labs":
            // Old Health shortcuts still have a destination. No permission prompt on open.
            AppNavigator.shared.request = .steps
        case "progress": AppNavigator.shared.request = .progress
        case "home": AppNavigator.shared.request = .home
        // The comeback nudge: Home, where the comeback session waits.
        case "comeback": AppNavigator.shared.request = .home
        case "routine": if let routine = SharedRoutine(url: url) { received = routine }
        default: break
        }
    }
}

/// Opens what a tapped notification points to, and lets banners show
/// while the app is open.
final class NotificationRouter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationRouter()
    var open: ((URL) -> Void)?

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let link = response.notification.request.content.userInfo["url"] as? String, let url = URL(string: link) else { return }
        await MainActor.run { NotificationRouter.shared.open?(url) }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        let id = notification.request.identifier
        if ["rest-end", "comeback", "reminder", "recap"].contains(id) {
            let quiet = await MainActor.run {
                let allowed = id == "rest-end" ? TrainingMode.canTrain : ExternalAccess.featuresOn
                return !allowed || NotificationPlanner.isSuppressed
            }
            if quiet { return [] }
        }
        return [.banner, .list, .sound]
    }
}

/// The three tabs (Home, Progress, Health) under the floating nav
/// (Shell.swift). Each tab keeps its own navigation stack, made the first
/// time the tab is opened and kept while you switch, so a tab comes back
/// where you left it. Pages pushed from a tab keep the nav with that tab lit;
/// the logger, Done and Profile cover it.
struct RootView: View {
    @Environment(WorkoutSession.self) private var session
    @State private var tab: AppTab = .home
    /// Tabs opened so far: their stacks stay alive.
    @State private var opened: Set<AppTab> = [.home]
    /// The one Profile, over whichever tab is showing.
    @State private var profile = ProfilePresenter.shared
    @State private var homePath = NavigationPath()
    @State private var progressPath = NavigationPath()
    @State private var healthPath = NavigationPath()
    /// Each tab's ask to show its top (`tabTop`).
    @State private var tops = TabTops()
    /// The nav steps aside while the keyboard is up.
    @State private var keyboardUp = false
    /// Build 29: and while a number pad is up.
    @State private var pads = PadPresence.shared
    /// Build 30: a page with its own key docked over the nav.
    @State private var docked = DockedKeys.shared
    /// Home's own page is showing on its tab, not one pushed over it.
    @State private var homeFront = HomeFront.shared
    /// The grey at the foot of the screen (`ShellGround`).
    private var ground: ShellGround { ShellGround.of(tab: tab, atRoot: homeFront.atRoot) }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The keyboard or a number pad is up: no nav, no rest pill.
    private var navAside: Bool { keyboardUp || pads.up }
    /// How the nav and the toast over it come and go: up from the foot, or
    /// a fade under Reduce Motion.
    private var footArrival: AnyTransition {
        reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity)
    }
    /// The rest pill grows in beside the tabs; under Reduce Motion it fades.
    private var pillArrival: AnyTransition {
        reduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity)
    }
    /// Out of the keyboard's way at once: the foot rides up with the
    /// keyboard, so a slow exit would show over its keys.
    private var asideTravel: Animation? {
        keyboardUp ? nil : BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion)
    }
    /// The screen, safe areas in: the SE gets the smaller pill.
    @State private var screenHeight: CGFloat = 874
    private var smallScreen: Bool { screenHeight < 700 }
    /// A workout is under way and isn't on screen: the pill shows.
    private var showsRestPill: Bool { session.isActive && !session.showsLogger && !session.showsDone }
    /// Staged paywall for the debug screenshot walk.
    @State private var proShown = false
    /// Home's workout card zooms open into the live workout.
    @Namespace private var workoutZoom
    /// One zoom namespace per tab's stack (`zoomNamespace`), so a screen
    /// open in two tabs at once never finds the other tab's source.
    @Namespace private var homeZoom
    @Namespace private var progressZoom
    @Namespace private var healthZoom

    var body: some View {
        @Bindable var session = session
        ZStack {
            ForEach(AppTab.allCases) { t in
                if opened.contains(t) {
                    page(t)
                        .environment(\.tabShown, tab == t)
                        .opacity(tab == t ? 1 : 0)
                        // Pages swap at once; only the nav's pill moves.
                        .animation(nil, value: tab)
                        .allowsHitTesting(tab == t)
                        .accessibilityHidden(tab != t)
                        .zIndex(tab == t ? 1 : 0)
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // A container of its own, so the nav can leave and come back.
            ZStack(alignment: .bottom) {
            if !navAside {
                VStack(spacing: BottomNav.accessoryGap) {
                    // Build 28: a finished workout just deleted, with Undo.
                    // Profile and Done draw it themselves while they cover this.
                    WorkoutDeletedToast(place: .tabs)
                    // Build 29: the workout rides in the nav's own row, a
                    // round rest pill left of the tabs, centred with them
                    // as one group; lists need no room for a second bar.
                    HStack(spacing: BottomNav.pillGap(small: smallScreen)) {
                        if showsRestPill {
                            RestPill(size: BottomNav.pill(small: smallScreen), tint: ground.glass)
                                .transition(pillArrival)
                        }
                    BottomNav(selection: $tab, reselect: { again in
                        // The current tab tapped again goes back to its
                        // root, or at its root, to its top.
                        if path(again).isEmpty {
                            tops.animated = true
                            showTop(again)
                        } else {
                            Motion.perform(Motion.change, reduceMotion: reduceMotion) { setPath(again, NavigationPath()) }
                        }
                    }, switched: { next in
                        // Another tab always opens at its root and its top,
                        // and is there when it shows: nothing slides.
                        var t = Transaction()
                        t.disablesAnimations = true
                        withTransaction(t) {
                            opened.insert(next)
                            setPath(next, NavigationPath())
                            tops.animated = false
                            showTop(next)
                        }
                    }, tint: ground.glass)
                    }
                    .animation(Motion.animation(Motion.change, reduceMotion: reduceMotion), value: showsRestPill)
                }
                .animation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion),
                           value: WorkoutDeletedToast.shownID(at: .tabs, session))
                .padding(.bottom, BottomNav.lift)
                // Build 29: the page fades into its own colour under the
                // pill, edge to edge and down past the home indicator.
                .frame(maxWidth: .infinity)
                .background(alignment: .bottom) {
                    NavEdgeFade(color: ground.page)
                        .opacity(docked.up ? 0 : 1)
                        .animation(BruutSpring.pick(BruutSpring.fade, reduceMotion: reduceMotion), value: docked.up)
                        .padding(.bottom, -NavEdgeFade.below)
                }
                .splashArrival(.nav)
                .transition(footArrival)
            }
            }
            .animation(asideTravel, value: navAside)
        }
        .environment(\.tabTops, tops)
        .onGeometryChange(for: CGFloat.self) { $0.size.height + $0.safeAreaInsets.top + $0.safeAreaInsets.bottom } action: {
            screenHeight = $0
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardUp = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardUp = false }
        .onChange(of: tab, initial: true) { _, now in _ = opened.insert(now) }
        // The walk draws the logger and Done over the tabs (below) instead.
        .fullScreenCover(isPresented: ScreenStage.inline ? .constant(false) : $session.showsLogger) {
            // The zoom lets a swipe down or a pinch close the cover, and a
            // press on the top bar with a little travel could start one and
            // drop the logger. Only the minimise chevron closes it.
            LoggerView()
                .navigationTransition(.zoom(sourceID: WorkoutZoom.id, in: workoutZoom))
                .interactiveDismissDisabled()
        }
        .overlay {
            if profile.staged { ProfileRoot() }
        }
        // The screenshot walk's logger and Done, drawn over the tabs from the
        // first frame as their covers show them: a cover asked for during a
        // busy launch was dropped, every time on the smallest iPhone.
        .overlay {
            if ScreenStage.inline, session.showsDone {
                DoneView()
            } else if ScreenStage.inline, session.showsLogger {
                LoggerView()
            }
        }
        .fullScreenCover(isPresented: ScreenStage.inline ? .constant(false) : $session.showsDone) { DoneView() }
        .fullScreenCover(isPresented: $profile.isShown, onDismiss: { profile.path = NavigationPath() }) {
            ProfileRoot()
        }
        // The logger and Done cover everything: Profile steps aside for them.
        .onChange(of: session.showsLogger) { _, shown in if shown { profile.close() } }
        .onChange(of: session.showsDone) { _, shown in
            if shown { profile.close() }
            if ScreenStage.inline { ScreenStage.note("showsDone \(shown)") }
        }
        .environment(\.workoutZoom, workoutZoom)
        // A screen an App Intent, a widget or a link asked for (AppNavigator).
        .onChange(of: AppNavigator.shared.request, initial: true) {
            var paths = AppNavigator.Paths(home: homePath, progress: progressPath, health: healthPath)
            AppNavigator.shared.apply(tab: &tab, paths: &paths)
            homePath = paths.home
            progressPath = paths.progress
            healthPath = paths.health
        }
        .onAppear {
            Perf.rootAppeared()
            stageForScreens()
        }
        .sheet(isPresented: $proShown, onDismiss: proClosed) {
            ProOfferSheet { proShown = false }
        }
        .task {
            // After the zoom into Home has landed.
            if ProOffer.pending && ExternalAccess.featuresOn {
                try? await Task.sleep(for: .milliseconds(ProOffer.staged ? 600 : 1300))
                guard !Task.isCancelled, ExternalAccess.featuresOn, ProOffer.pending else { return }
                proShown = true
            } else if ProOffer.startAfter {
                // Start on the payoff, with no Pro sheet to close first.
                try? await Task.sleep(for: .milliseconds(1300))
                guard !Task.isCancelled, TrainingMode.canTrain, ProOffer.startAfter else { return }
                ProOffer.clear()
                if !session.isActive { session.start() }
            }
        }
    }

    private func path(_ t: AppTab) -> NavigationPath {
        switch t {
        case .home: homePath
        case .progress: progressPath
        case .health: healthPath
        }
    }

    private func setPath(_ t: AppTab, _ value: NavigationPath) {
        switch t {
        case .home: homePath = value
        case .progress: progressPath = value
        case .health: healthPath = value
        }
    }

    private func showTop(_ t: AppTab) {
        switch t {
        case .home: tops.home += 1
        case .progress: tops.progress += 1
        case .health: tops.health += 1
        }
    }

    /// The Pro sheet closed: it never comes back, and Start on the payoff
    /// goes on to the logger.
    private func proClosed() {
        let start = ProOffer.startAfter
        ProOffer.clear()
        if start, TrainingMode.canTrain, !session.isActive { session.start() }
    }

    @ViewBuilder private func page(_ t: AppTab) -> some View {
        switch t {
        case .home: stack(t, $homePath, homeZoom) { HomeView(path: $homePath) }
        case .health: stack(t, $healthPath, healthZoom) { HealthTab(path: $healthPath) }
        case .progress: stack(t, $progressPath, progressZoom) { ProgressTab(path: $progressPath) }
        }
    }

    /// Design-review renders (Scripts/screens.sh): `-screen progress` and
    /// the like open that screen at launch, so a Simulator screenshot needs
    /// no UI-test taps. UI tests only.
    private func stageForScreens() {
        guard Motion.uiTesting, let screen = UserDefaults.standard.string(forKey: "screen") else { return }
        // A stop nobody stages: Home would be photographed under its name.
        guard stage(screen) else { return ScreenStage.unknown(screen) }
        // A stop on a page is confirmed by the page itself (`notesStagedPage`);
        // one on a tab's own root is on screen now.
        if (profile.staged ? profile.path : path(tab)).isEmpty { ScreenStage.rootAppeared() }
    }

    /// False when no such screen is staged here.
    private func stage(_ screen: String) -> Bool {
        switch screen {
        case "home": tab = .home
        case "progress", "progressDoors": tab = .progress
        case "calendar", "calendarScrolled":
            tab = .progress
            progressPath.append(CalendarLink())
        case "lift":
            tab = .progress
            progressPath.append(Route.lift("Bench Press"))
        case "allLifts":
            tab = .progress
            progressPath.append(Route.allLifts)
        case "records":
            tab = .progress
            progressPath.append(Route.records)
        case "badges", "badgeDetail":
            tab = .progress
            progressPath.append(Route.badges)
        case "muscles", "muscleCallout":
            tab = .progress
            progressPath.append(Route.muscles)
        case "yearInIron":
            // The book is a cover over the tab (ProgressTab opens it).
            tab = .progress
        case "recap":
            tab = .progress
            progressPath.append(Route.monthlyRecap)
        case "body", "logSheet":
            tab = .progress
            progressPath.append(Route.body)
        case "weighIns":
            tab = .progress
            progressPath.append(Route.body)
            progressPath.append(Route.weighIns)
        case "volume":
            tab = .progress
            progressPath.append(Route.volume)
        case "workoutEdit":
            tab = .progress
            progressPath.append(Route.workoutEdit)
        case "supplements":
            tab = .health
            healthPath.append(Route.supplements)
        case "calculators":
            tab = .health
            healthPath.append(Route.calculators)
        case "calcPad":
            // Maintenance opens its number pad when it sees this screen.
            tab = .health
            healthPath.append(Route.calculator(.maintenance))
        case "calcMaintenance", "calcProtein", "calcMacros", "calcBmi", "calcBodyFat", "calcFfmi", "calcMax", "calcScore":
            tab = .health
            let name = screen.dropFirst(4).lowercased()
            if let kind = CalcKind.allCases.first(where: { $0.rawValue.lowercased() == name }) {
                healthPath.append(Route.calculator(kind))
            }
        case "measurements":
            tab = .health
            healthPath.append(Route.measurements)
        case "measureLog", "measurePad", "measureFilled":
            // The page reads the last two itself: the pad open, the list filled in.
            tab = .health
            healthPath.append(Route.measure(nil))
        case "bodyPart":
            tab = .health
            healthPath.append(Route.bodyPart(.waist))
        case "water", "drink":
            tab = .home
            homePath.append(Route.water)
        case "health": tab = .health
        case "steps":
            tab = .health
            healthPath.append(Route.steps)
        case "preview":
            tab = .home
            homePath.append(Route.workout)
        case "programs":
            tab = .home
            homePath.append(Route.programs)
        case "program":
            tab = .home
            homePath.append(Route.programs)
            homePath.append(Route.program("Power Upper Lower"))
        case "editor":
            // HomeView pushes the plan's editor when it sees this screen.
            tab = .home
        case "library", "libraryCustom", "customExercise":
            // "libraryCustom": searching for your own lift (-customDemo);
            // "customExercise": the page to make one, over the library.
            tab = .home
            homePath.append(Route.library(dumbbells: false))
        case "plans":
            tab = .home
            homePath.append(Route.plans)
        case "howto":
            tab = .home
            homePath.append(Route.howTo("Bench Press"))
        case "howtoDeadlift":
            tab = .home
            homePath.append(Route.howTo("Deadlift"))
        case "programWaves":
            tab = .home
            homePath.append(Route.programs)
            homePath.append(Route.program("Training Max Waves"))
        // The workout's stops are staged here, in the first update, with no
        // waits: the logger or Done is in the first frame. Work deferred past
        // the first frames (a `Task.sleep`, a run loop timer) often never ran
        // at all on a busy runner, so a stop staged that way came out as the
        // plain tab in full walks and on the smallest iPhone every time; the
        // walk's log has the app's main thread when a stop is stuck. Each
        // stop notes when it's on screen (`ScreenStage.ready`) and
        // Scripts/screens.sh waits for it.
        case "loggerEmpty", "loggerPad", "loggerMid", "record", "done", "logger", "share",
             "doneNormal", "doneShort", "doneFirst",
             "loggerNotes", "loggerNoteSheet", "doneNotes",
             "loggerPlates", "loggerPlatesOdd", "loggerEZ", "loggerDumbbells", "loggerGreen",
             "loggerPadReps", "loggerRestPad", "loggerGo", "loggerSuperset", "loggerBodyweight", "loggerKgPad", "loggerSwap":
            ScreenStage.inline = true
            // Once a process: a second appearance mustn't tick the sets again.
            guard !ScreenStage.workoutStaged else { break }
            ScreenStage.workoutStaged = true
            MainWatch.start()
            if screen == "loggerEmpty" {
                session.startEmpty()
                break
            }
            // "loggerPad": LoggerView opens the pad on set 1's weight when
            // it appears.
            session.start()
            // The notes stops: a note on set 1 and on the workout (the
            // logger opens set 1's note sheet on "loggerNoteSheet").
            if ["loggerNotes", "loggerNoteSheet", "doneNotes"].contains(screen) {
                session.setNote("Paused 1 s on the chest. Belt on from here.", lift: session.lift.id, set: 0)
                session.setWorkoutNote("Gym was packed: benched in the far rack.")
            }
            // The plate panel's stops, build 26: LoggerView opens it on the
            // lift made current here.
            switch screen {
            case "loggerPlates", "loggerPlatesOdd":
                if let i = session.lifts.firstIndex(where: { $0.equipment == .barbell }) { session.select(i) }
                // 230 lb, or 105 kg; then a weight no plates make.
                session.pickWeight(screen == "loggerPlatesOdd" ? 227 : Units.current == .kg ? Units.pounds(105, .kg) : 230)
            case "loggerEZ":
                if let curl = ExerciseLibrary.named("EZ-Bar Curl") { session.addLift(curl) }
                session.pickWeight(Units.current == .kg ? Units.pounds(27.5, .kg) : 65)
            case "loggerDumbbells":
                if let i = session.lifts.firstIndex(where: { $0.equipment == .dumbbell }) {
                    session.select(i)
                } else if let press = ExerciseLibrary.named("Incline DB Press") {
                    session.addLift(press)
                }
                session.pickWeight(Units.current == .kg ? Units.pounds(22.5, .kg) : 55)
            // Build 29's set pad and rest stops: rest running under the pad,
            // rest over (Go), a superset mid-way and a bodyweight lift.
            case "loggerRestPad":
                _ = session.log(0)
            case "loggerGo":
                _ = session.log(0)
                session.stageRestOver()
            case "loggerSuperset":
                if session.lifts.count > 1 {
                    session.makeSuperset(session.lifts[0].id, with: session.lifts[1].id, rest: 90)
                    session.select(0)
                    _ = session.log(0)
                    session.skipRest()
                }
            case "loggerBodyweight":
                if let pull = ExerciseLibrary.named("Pull-Up") { session.addLift(pull) }
            case "loggerGreen":
                // Two sets, a drop set and a note in a row, one to go.
                let id = session.lift.id
                while session.currentSets.count < 4 { session.addSet(to: id) }
                _ = session.makeDrop(2, of: id)
                session.setNote("Paused 1 s on the chest.", lift: id, set: 0)
                _ = session.log(0)
                _ = session.log(1)
                if let drop = session.drops[id]?.first { session.toggleDrop(drop.id, lift: id) }
                _ = session.openRecordBanner()
                session.recordSheetClosed()
            default: break
            }
            // "share": Done with its share sheet up (DoneView opens it).
            guard ["loggerMid", "record", "done", "share", "doneNotes", "loggerNotes",
                   "doneNormal", "doneShort", "doneFirst"].contains(screen) else { break }
            // A record needs a best to beat: 5 lb over it on set 1
            // (the trained account's lifts have one). Build 29's finish
            // states: "doneNormal" and "doneFirst" (a fresh log) set none.
            if !["loggerMid", "loggerNotes", "doneNormal", "doneFirst"].contains(screen), session.lift.best > 0 {
                session.pickWeight(session.lift.best + 5)
            }
            // A first-ever workout has no weights yet: give its first three
            // sets the empty bar's worth so they log (a weightless set doesn't).
            if screen == "doneFirst" {
                let start = Units.current == .kg ? Units.pounds(60, .kg) : 135
                for i in 0..<3 where session.lift.equipment.hasWeight && session.currentSets[safe: i]?.weight == 0 {
                    session.focus(i, .weight)
                    session.pickWeight(start)
                }
                session.focus(0, .weight)
            }
            let first = session.log(0)
            if screen != "record" {
                _ = session.log(1)
            }
            ScreenStage.note("staged log \(first) \(session.setsDone)")
            if ["done", "share", "doneNotes", "doneNormal", "doneShort", "doneFirst"].contains(screen) {
                // Three sets in, so it reads Trained, not a short session;
                // "doneShort" stops at two.
                if screen != "doneShort" { _ = session.log(2) }
                ScreenStage.note("staged sets active \(session.isActive) done \(session.setsDone) of \(session.setsTotal) logged \(session.hasLoggedWork) stopped \(session.hasStoppedWork) safety \(session.pausedForSafety) lifts \(session.lifts.count)")
                session.finish()
                ScreenStage.note("staged finish done \(session.showsDone) at \(session.finishedAt != nil) conflict \(session.recoveryConflict) failed \(session.historySaveFailed) active \(session.isActive)")
            }
            if screen == "loggerMid" {
                // The stop is rest running with set 1's record in the tile;
                // the record's own drop is the "record" stop. Its 20 s hold
                // in UI tests lasted to the screenshot on some runs and not
                // others, so it's put away here as a tap on it would.
                _ = session.openRecordBanner()
                session.recordSheetClosed()
            }
        case "profile", "iconPicker", "settings", "equipment", "prfWorkout", "prfBody", "prfHealth",
             "prfNotifications", "prfFeel", "prfAppearance", "prfPrivacy", "prfTerms", "prfEdit", "prfLessons",
             "prfVoice", "prfData", "prfExport", "prfErase", "prfUnits", "prfWater":
            // Profile drawn over the tabs from the first frame, as its cover
            // shows it: a cover asked for during a busy launch was dropped
            // about one run in two. The page asked for is on its stack.
            var path = NavigationPath()
            if screen == "iconPicker" { path.append(Route.appIcon) }
            if screen == "settings" { path.append(Route.settings) }
            if screen == "equipment" { path.append(Route.equipment) }
            if let page = PrfRoute(screen: screen) { path.append(page) }
            // Build 29: Export is the Your data page, not a sheet.
            if screen == "prfExport" { path.append(PrfRoute.data) }
            profile.path = path
            profile.staged = true
        case "homeActive", "homeGo":
            // Home with a workout under way: two sets logged, the logger
            // put away, the rest pill beside the tabs.
            tab = .home
            ScreenStage.inline = true
            guard !ScreenStage.workoutStaged else { break }
            ScreenStage.workoutStaged = true
            session.start()
            _ = session.log(0)
            _ = session.log(1)
            // Build 29: "homeGo" is the rest pill once rest has run out.
            if screen == "homeGo" { session.stageRestOver() }
            session.showsLogger = false
            ScreenStage.ready("active")
        default: return false
        }
        return true
    }

    private func stack<Content: View>(_ tab: AppTab, _ path: Binding<NavigationPath>, _ zoom: Namespace.ID,
                                      @ViewBuilder _ content: () -> Content) -> some View {
        NavigationStack(path: path) {
            content()
                .toolbarVisibility(.hidden, for: .navigationBar)
                .navigationDestination(for: Route.self) { route in
                    RouteScreen(route: route, zoom: zoom, reset: { path.wrappedValue = NavigationPath() },
                                switchTo: { next in
                                    // The training pages' tool pills: the page on top
                                    // gives way to the next, at once, as a switch.
                                    var t = Transaction()
                                    t.disablesAnimations = true
                                    withTransaction(t) {
                                        if !path.wrappedValue.isEmpty { path.wrappedValue.removeLast() }
                                        path.wrappedValue.append(next)
                                    }
                                })
                    .notesStagedPage()
                }
                .navigationDestination(for: CalendarLink.self) { _ in WorkoutCalendarView().notesStagedPage() }
                .navigationDestination(for: YearInIronLink.self) { link in YearInIronPage(year: link.year) }
        }
        .environment(\.zoomNamespace, zoom)
        // The nav steps aside while the keyboard is up.
        .environment(\.navRoom, navAside ? 0 : BottomNav.room(workout: false))
    }
}

/// The screenshot walk's covers: the logger or Done is on screen. UI tests
/// read it to ask again for a cover a busy launch dropped.
enum ScreenStage {
    static var coverUp = false
    /// The walk draws the logger and Done in place of their covers.
    static var inline = false
    /// The walk's workout is started (and its sets ticked) once a process.
    static var workoutStaged = false

    /// The stop the walk asked for (`-screen`), UI tests only.
    static var screen: String? {
        Motion.uiTesting ? UserDefaults.standard.string(forKey: "screen") : nil
    }

    /// What each staged stop waits for: the piece that has to be on screen
    /// before the walk's screenshot is worth taking.
    private static func waitsFor(_ screen: String) -> String? {
        switch screen {
        case "logger", "loggerMid", "record", "loggerEmpty", "loggerNotes", "loggerNoteSheet", "loggerPlates",
             "loggerPlatesOdd", "loggerEZ", "loggerDumbbells", "loggerGreen", "loggerGo", "loggerSuperset": "logger"
        case "loggerPad", "loggerPadReps", "loggerRestPad", "loggerBodyweight", "loggerKgPad": "pad"
        case "done", "share", "doneNotes", "doneNormal", "doneShort", "doneFirst": "done"
        case "loggerSwap": "library"
        case "editor": "editor"
        case "homeActive", "homeGo": "active"
        default: nil
        }
    }

    /// Notes `piece` (the logger, the pad, Done, the editor) as on screen,
    /// and "ready" when it is the piece this stop waits for. UI tests only.
    static func ready(_ piece: String) {
        guard let screen, let wanted = waitsFor(screen) else { return }
        note(piece == wanted ? "ready \(piece)" : "shown \(piece)")
        if piece == wanted { noteDrawn(screen) }
    }

    /// The walk asked for a screen the app doesn't stage (a stale name, a
    /// typo). Nothing is noted as on screen, so the walk stops at it, and a
    /// Debug build stops too. UI tests only.
    static func unknown(_ screen: String) {
        guard Motion.uiTesting else { return }
        note("unknown screen \(screen)")
        assertionFailure("No screen named \(screen) to stage")
    }

    private static var rootNoted = false

    /// "root <screen>", once a process: the page the walk asked for has
    /// appeared. Its first frame may still be on the way (`noteDrawn`).
    static func rootAppeared() {
        guard let screen, !rootNoted else { return }
        rootNoted = true
        note("root \(screen)")
        // A stop that waits for a piece is drawn when the piece is (`ready`).
        if waitsFor(screen) == nil { noteDrawn(screen) }
    }

    /// "drawn <screen>" once the main thread is free again after that: a
    /// page slow to lay out holds it up, so .github/v13c/screens.sh waits
    /// for this before it takes the picture. A timer on the main run loop
    /// goes off only after the frame in hand has been handed over.
    private static func noteDrawn(_ screen: String) {
        StageTimer.after(0.25) { note("drawn \(screen)") }
    }

    static func note(_ line: String) {
        guard Motion.uiTesting else { return }
        write(line)
    }

    private static var timedRuns = 0

    /// Runs `work`, and for the first few runs in a UI-test process notes
    /// when it started and how long it took.
    static func timed<T>(_ label: String, _ work: () -> T) -> T {
        guard Motion.uiTesting, timedRuns < 8 else { return work() }
        timedRuns += 1
        let started = Date()
        note("\(label) start")
        let out = work()
        note("\(label) \(Int(Date().timeIntervalSince(started) * 1000)) ms")
        return out
    }

    /// Appends a line to the file Scripts/screens.sh reads in the app's
    /// container (Caches/screen-stage.txt) to know a staged stop is on
    /// screen, with the seconds since the process started, so the walk's log
    /// shows how long it took. From any thread (MainWatch's too).
    nonisolated static func write(_ line: String) {
        guard let url = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("screen-stage.txt") else { return }
        let seconds = Perf.processStart().map { Date().timeIntervalSince1970 - $0 } ?? -1
        let text = Data("\(line) \(String(format: "%.1f", seconds))s\n".utf8)
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(text)
            try? handle.close()
        } else {
            try? text.write(to: url)
        }
    }
}

extension View {
    /// A pushed page that the walk may have asked for (`-screen`): it notes
    /// itself as it appears. UI tests only.
    func notesStagedPage() -> some View {
        onAppear { ScreenStage.rootAppeared() }
    }
}

/// The screenshot walk's check on the main thread, for its workout stops
/// (UI tests only): a thread of its own asks the main queue to answer every
/// second for a minute. One that takes over 3 s puts "main blocked" in the
/// note file, then how long it took when it does answer, so a stop that
/// never draws says whether the main thread was stuck or idle.
nonisolated enum MainWatch {
    static func start() {
        let thread = Thread {
            for i in 0..<60 {
                let answered = DispatchSemaphore(value: 0)
                let asked = Date()
                DispatchQueue.main.async { answered.signal() }
                if answered.wait(timeout: .now() + 3) == .timedOut {
                    ScreenStage.write("main blocked")
                    answered.wait()
                    ScreenStage.write("main answered after \(String(format: "%.1f", Date().timeIntervalSince(asked)))s")
                } else if i % 10 == 0 {
                    ScreenStage.write("main ok")
                }
                Thread.sleep(forTimeInterval: 1)
            }
        }
        thread.name = "MainWatch"
        thread.start()
    }
}

/// Runs a step of the screenshot walk's staging later on the main run
/// loop, with a plain timer: no `Task.sleep`, whose wake-up needs a free
/// thread of Swift's shared pool and came too late on a busy runner.
/// UI tests only.
final class StageTimer: NSObject {
    private let body: () -> Void

    private init(_ body: @escaping () -> Void) {
        self.body = body
    }

    @objc private func fire() { body() }

    static func after(_ seconds: TimeInterval, _ body: @escaping () -> Void) {
        let target = StageTimer(body)
        Timer.scheduledTimer(timeInterval: seconds, target: target, selector: #selector(StageTimer.fire), userInfo: nil, repeats: false)
    }
}

/// The screen a `Route` pushes, the same in every tab's stack and in
/// Profile's. `reset` empties the stack it's in (Programs' finish).
private struct RouteScreen: View {
    let route: Route
    let zoom: Namespace.ID
    let reset: () -> Void
    /// Puts another page in place of this one (the training pages' tool pills).
    var switchTo: ((Route) -> Void)? = nil

    var body: some View {
        switch route {
        case .workout: WorkoutPreview()
        case .programs: ProgramsView(onFinish: { reset() }, switchTo: switchTo)
            .zoomDestination(ZoomID.programs, in: zoom)
        case .programDay: ProgramDayView()
        case .muscles: MusclesView().zoomDestination(ZoomID.muscles, in: zoom)
        case .together: TrainTogetherView()
        case .steps: StepsView().zoomDestination(ZoomID.steps, in: zoom)
        case .monthlyRecap: MonthlyRecapView().zoomDestination(ZoomID.monthlyRecap, in: zoom)
        case .water: WaterTrackerView().zoomDestination(ZoomID.water, in: zoom)
        case .library(let dumbbells): ExerciseLibraryView(startKit: dumbbells ? .dumbbell : nil, pushed: true, switchTo: switchTo)
        case .plans: PlansView(switchTo: switchTo)
        case .howTo(let name): LiftHowToPage(name: name)
        case .program(let name):
            if let p = TrainingProgram.named(name) {
                ProgramDetailView(program: p) { reset() }
            } else {
                ProgramsView(onFinish: { reset() }, switchTo: switchTo)
            }
        case .lift(let name): LiftPage(name: name)
        case .allLifts: AllLiftsPage()
        case .workoutEdit: WorkoutEditStage()
        case .records: PlateWallView()
        case .badges: BadgesView()
        case .body: BodyPage()
        case .supplements: SupplementsPage()
        case .appIcon: AppIconPicker()
        case .settings: SettingsView()
        case .equipment: EquipmentSettingsView()
        case .volume: PrgVolumePage()
        case .trainingTime: TrainingWeeksPage(board: Dashboard(now: HomeDemo.now), time: true)
        case .weighIns: HltWeighInsPage()
        case .calculators: YourNumbersView()
        case .calculator(let kind): CalcRoutePage(kind: kind)
        case .measurements: MsrPage()
        case .measure(let site): MsrLogPage(start: site)
        case .bodyPart(let part): MsrPartPage(part: part)
        }
    }
}

// MARK: - Profile, one screen over every tab

/// Profile is one screen over the tabs, not a page each tab pushes: the
/// avatar on any tab opens it and its × puts it away.
@Observable
final class ProfilePresenter {
    static let shared = ProfilePresenter()
    var isShown = false
    /// The screenshot walk's Profile, drawn over the tabs without the cover
    /// (RootView.stageForScreens).
    var staged = false
    /// Profile's own stack: Equipment, Settings and the rest.
    var path = NavigationPath()

    /// Opens Profile at its top, or at `path` (a deep link).
    func show(_ path: NavigationPath = NavigationPath()) {
        self.path = path
        isShown = true
    }

    func close() {
        isShown = false
        staged = false
    }
}

/// Profile with its own navigation stack and zoom namespace, as RootView
/// presents it.
private struct ProfileRoot: View {
    @State private var presenter = ProfilePresenter.shared
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var zoom

    var body: some View {
        NavigationStack(path: $presenter.path) {
            ProfileView { presenter.close() }
                .navigationDestination(for: Route.self) { route in
                    RouteScreen(route: route, zoom: zoom, reset: { presenter.path = NavigationPath() })
                        .notesStagedPage()
                }
                .navigationDestination(for: CalendarLink.self) { _ in WorkoutCalendarView() }
        }
        .environment(\.zoomNamespace, zoom)
        // A workout deleted from Profile's calendar: its Undo, clear of the
        // home indicator. There is no nav here.
        .overlay(alignment: .bottom) {
            ZStack { WorkoutDeletedToast(place: .profile) }
                .animation(BruutSpring.pick(BruutSpring.settle, reduceMotion: reduceMotion),
                           value: WorkoutDeletedToast.shownID(at: .profile, session))
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
        }
    }
}

/// The zoom from Home's workout card into the live workout.
enum WorkoutZoom { static let id = "todayWorkout" }

extension EnvironmentValues {
    @Entry var workoutZoom: Namespace.ID? = nil
}

extension View {
    /// Marks the view the live workout zooms out of, when a zoom is set up.
    /// A key that isn't on the card in the middle of Home waits under an `id`
    /// of its own, so one alone has the workout's.
    @ViewBuilder func workoutZoomSource(_ ns: Namespace.ID?, id: String = WorkoutZoom.id) -> some View {
        if let ns {
            matchedTransitionSource(id: id, in: ns) { $0.clipShape(RoundedRectangle(cornerRadius: Radius.panel, style: .continuous)) }
        } else {
            self
        }
    }
}

// MARK: - Zoom transitions (F4)
//
// A screen grows out of the tile that opened it. RootView gives each tab's
// navigation stack its own namespace as `\.zoomNamespace`; a source reads it
// from the environment and marks itself with `.zoomSource(id, in:)`, and
// the destination says the same id with `.zoomDestination(id, in:)`, in its
// own file for a NavigationLink, a sheet or a cover, or in `stack(_:_:_:)`
// above for a `Route`. A view that opens its own detail (a sheet, a cover,
// a NavigationLink with a closure) can use a local `@Namespace` instead.
// With no namespace both are no-ops, so previews and sheets outside a stack
// keep the plain transition.

/// Zoom ids for destinations declared in `RootView.stack`.
enum ZoomID {
    /// Profile's monthly recap card into the recap.
    static let monthlyRecap = "zoom.monthlyRecap"
    /// Home’s water row into the tracker.
    static let water = "zoom.water"
    /// Home's muscles tile into the muscle map.
    static let muscles = "zoom.muscles"
    /// Home’s steps row and Progress into Steps.
    static let steps = "zoom.steps"
    /// The program tile into Programs.
    static let programs = "zoom.programs"
}

extension EnvironmentValues {
    /// The zoom namespace of the tab stack a view is in. Nil outside one.
    @Entry var zoomNamespace: Namespace.ID? = nil
}

extension View {
    /// Marks the view a screen zooms out of, clipped to a card's corners.
    @ViewBuilder func zoomSource(_ id: some Hashable, in ns: Namespace.ID?, cornerRadius: CGFloat = Radius.card) -> some View {
        if let ns {
            matchedTransitionSource(id: id, in: ns) { $0.clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)) }
        } else {
            self
        }
    }

    /// Makes this pushed or presented screen zoom out of the source with `id`.
    @ViewBuilder func zoomDestination(_ id: some Hashable, in ns: Namespace.ID?) -> some View {
        if let ns {
            navigationTransition(.zoom(sourceID: id, in: ns))
        } else {
            self
        }
    }
}
