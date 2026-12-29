#if DEBUG
import SwiftUI
import Testing
@testable import GymMaxx

@MainActor
@Suite("Build 17 retained navigation", .serialized)
struct RetainedNavigationV9Tests {
    @Test func legacyScreenDecodesToSteps() {
        #expect(AppTab.allCases.map(\.title) == ["Home", "Progress", "Health"])
        #expect(AppTab(rawValue: "health") == .health)
        #expect(BruutScreen(rawValue: "health") == .steps)
        #expect(BruutScreen.steps.url?.absoluteString == "bruut://steps")
        #expect(BruutScreen.healthHub.url?.absoluteString == "bruut://health")
        #expect(BruutScreen.calendar.url?.absoluteString == "bruut://calendar")
    }

    @Test func repeatedRequestsNeverStackOrDropHomesPages() {
        let navigator = AppNavigator()
        var paths = AppNavigator.Paths(home: NavigationPath(), progress: NavigationPath())
        var tab: AppTab = .home
        // Programs, and the program's page over it.
        paths.home.append(Route.programs)
        paths.home.append(Route.program("Push Pull Legs"))
        paths.progress.append(Route.body)
        paths.progress.append(Route.supplements)
        for _ in 0..<2 {
            navigator.request = .steps
            navigator.apply(tab: &tab, paths: &paths)
            #expect(navigator.request == nil)
            #expect(tab == .health)
            #expect(paths.health.count == 1)
            #expect(paths.progress.count == 2)
            #expect(paths.home.count == 2)
        }
        navigator.request = .healthHub
        navigator.apply(tab: &tab, paths: &paths)
        #expect(paths.health.count == 0)
        #expect(tab == .health)
        navigator.request = .progress
        navigator.apply(tab: &tab, paths: &paths)
        #expect(paths.progress.count == 0)
        // Today's plan and water are on Home: each in place of what was open.
        for screen in [BruutScreen.plan, .plan, .water] {
            tab = .progress
            navigator.request = screen
            navigator.apply(tab: &tab, paths: &paths)
            #expect(tab == .home)
            #expect(paths.home.count == 1)
        }
        navigator.request = .home
        navigator.apply(tab: &tab, paths: &paths)
        #expect(paths.home.count == 0)
    }
}
#endif
