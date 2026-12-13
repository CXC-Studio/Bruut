#if DEBUG
import SwiftUI
import Testing
@testable import GymMaxx

@MainActor
@Suite("V9 retained navigation", .serialized)
struct RetainedNavigationV9Tests {
    @Test func legacyScreenDecodesToSteps() {
        #expect(AppTab.allCases.map(\.title) == ["Home", "Train", "Progress"])
        #expect(AppTab(rawValue: "health") == nil)
        #expect(BruutScreen(rawValue: "health") == .steps)
        #expect(BruutScreen.steps.url?.absoluteString == "bruut://steps")
        #expect(BruutScreen.calendar.url?.absoluteString == "bruut://calendar")
    }

    @Test func repeatedStepsRequestNeverStacksOrDropsTrain() {
        let navigator = AppNavigator()
        var paths = AppNavigator.Paths(home: NavigationPath(), train: NavigationPath(), progress: NavigationPath())
        var tab: AppTab = .train
        paths.train.append(Route.workout)
        paths.home.append(Route.water)
        paths.progress.append(Route.body)
        paths.progress.append(Route.supplements)
        for _ in 0..<2 {
            navigator.request = .steps
            navigator.apply(tab: &tab, paths: &paths)
            #expect(navigator.request == nil)
            #expect(tab == .progress)
            #expect(paths.progress.count == 1)
            #expect(paths.home.count == 1)
            #expect(paths.train.count == 1)
        }
        navigator.request = .progress
        navigator.apply(tab: &tab, paths: &paths)
        #expect(paths.progress.count == 0)
        navigator.request = .water
        navigator.apply(tab: &tab, paths: &paths)
        #expect(tab == .home)
        #expect(paths.home.count == 1)
        #expect(paths.train.count == 1)
    }
}
#endif
