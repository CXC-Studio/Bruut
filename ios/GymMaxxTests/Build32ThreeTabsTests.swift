#if DEBUG
import Foundation
import SwiftUI
import Testing
@testable import GymMaxx

/// Build 32: the Train tab is gone. The three tabs and their bar, what used
/// to open Train opening Home, the header's way to the program, the names
/// the sections' controls got back, and every stop of the screenshot walks
/// still having a screen.
@MainActor
@Suite("Build 32 three tabs", .serialized)
struct Build32ThreeTabsTests {
    // MARK: The bar

    @Test func homeProgressAndHealthInThatOrder() {
        #expect(AppTab.allCases == [.home, .progress, .health])
        #expect(AppTab.allCases.map(\.title) == ["Home", "Progress", "Health"])
        #expect(AppTab(rawValue: "train") == nil)
        #expect(Set(AppTab.allCases.map(\.symbol)).count == 3)
    }

    /// The width comes from the cells: a tab fewer is a cell and a gap less.
    @Test func theBarIsAsWideAsItsCells() {
        #expect(BottomNav.width() == 234)
        #expect(BottomNav.width(tabs: 4) - BottomNav.width(tabs: 3) == BottomNav.cell + BottomNav.cellGap)
        #expect(BottomNav.width(tabs: 1) == BottomNav.wideCell + 2 * BottomNav.inset)
    }

    /// Alone it stands well inside the small iPhone's margins, and with the
    /// rest pill beside it the two still fit.
    @Test func theBarFitsTheSmallIPhone() {
        let page = 375 - 2 * BruutMetrics.compact.gutter
        #expect(BottomNav.width() < page)
        #expect(BottomNav.pill(small: true) + BottomNav.pillGap(small: true) + BottomNav.width() == 289)
        #expect(289 <= page)
        // Every cell is a full target.
        #expect(BottomNav.cell >= Space.minHit)
        #expect(BottomNav.wideCell >= Space.minHit)
    }

    // MARK: What opened Train

    @Test func todaysPlanIsTheWorkoutsPageOnHome() throws {
        let to = try #require(AppNavigator.landing(.plan))
        #expect(to.tab == .home)
        #expect(to.page == .route(.workout))
        #expect(BruutScreen.plan.url?.absoluteString == "bruut://plan")
    }

    /// The widget's link from another tab: Home shows, and the request is
    /// answered once.
    @Test func aRequestForThePlanSelectsHome() {
        let navigator = AppNavigator()
        for start in [AppTab.progress, .health, .home] {
            var paths = AppNavigator.Paths(home: NavigationPath(), progress: NavigationPath())
            var tab = start
            navigator.request = .plan
            navigator.apply(tab: &tab, paths: &paths)
            #expect(tab == .home)
            #expect(navigator.request == nil)
            // Nothing waits: the tab stays where it is put.
            tab = .health
            navigator.apply(tab: &tab, paths: &paths)
            #expect(tab == .health)
        }
    }

    @Test func everyScreenHasItsPlace() {
        for screen in BruutScreen.allCases where screen != .workout {
            #expect(AppNavigator.landing(screen) != nil, "\(screen) opens nothing")
        }
        // The workout is over the tabs: the session opens it.
        #expect(AppNavigator.landing(.workout) == nil)
        #expect(AppNavigator.landing(.water)?.page == .route(.water))
        #expect(AppNavigator.landing(.calendar)?.tab == .progress)
        #expect(AppNavigator.landing(.calendar)?.page == .calendar)
        #expect(AppNavigator.landing(.steps)?.tab == .health)
    }

    // MARK: The header's program line

    @Test func onAProgramTheLineOpensIt() {
        let line = HomeHeaderLine.make(program: "Push Pull Legs", week: "Week 3", greeting: "Good morning, Sam")
        #expect(line.text == "Push Pull Legs · week 3")
        #expect(line.program == "Push Pull Legs")
        // The page View program opens.
        #expect(HomeSections.program(line.program) == .program("Push Pull Legs"))
        // A program whose week isn't known still has its page.
        #expect(HomeHeaderLine.make(program: "Training Max Waves", week: nil, greeting: "").text == "Training Max Waves")
    }

    @Test func withNoProgramTheLineIsOnlyWords() {
        for none in [nil, ""] as [String?] {
            let line = HomeHeaderLine.make(program: none, week: nil, greeting: "Good morning, Sam")
            #expect(line.text == "Good morning, Sam")
            #expect(line.program == nil)
        }
        #expect(HomeSections.program(nil) == .programs)
    }

    // MARK: Identifiers

    @Test func theLibraryAnswersToTrainsNames() {
        #expect(TrnLibraryRow.allCases.map(\.identifier) == ["trainPrograms", "exerciseLibrary", "trainEmpty", "quickLog"])
    }

    /// The other names are written where the control is drawn, once each.
    /// (The routines' own page lists them under the same names, as it did
    /// over Train.)
    @Test func theSectionsControlsHaveOneNameEach() throws {
        let drawn: [(file: String, names: [String])] = [
            ("GymMaxx/Features/Train/TrainSections.swift",
             ["trainComingProgram", #"trainComing\(c.index)"#, "trainPlans", #"routine-\(i)"#, "newRoutine", "yourPlans"]),
            ("GymMaxx/Features/Home/HomeCardViews.swift", ["trainNow", "trainViewProgram", "changeProgram", "homeGreeting"]),
        ]
        for (file, names) in drawn {
            let text = Self.uncommented(try Self.text(file))
            for name in names {
                let found = text.components(separatedBy: "\"\(name)\"").count - 1
                #expect(found == 1, "\(name) is written \(found) times")
            }
        }
        let files = try Self.swift(in: "GymMaxx/Features/Home") + Self.swift(in: "GymMaxx/Features/Train")
        #expect(files.count > 20)
        // Home's own prefix, from when both tabs were alive at once.
        #expect(!files.contains { $0.contains("\"home-") })
    }

    // MARK: The screenshot walks

    /// A stop the app doesn't stage used to be a picture of Home under the
    /// stop's name. The app stops on one now; this finds it sooner.
    @Test func everyStopHasAScreen() throws {
        let app = try Self.text("GymMaxx/App/GymMaxxApp.swift")
        let start = try #require(app.range(of: "private func stage(_ screen: String) -> Bool {"))
        let end = try #require(app.range(of: "private func stack<", range: start.upperBound..<app.endIndex))
        let cases = Self.matches(#"(?m)^        case ((?:"\w+",?\s*)+):"#, in: String(app[start.upperBound..<end.lowerBound]))
        let staged = Set(cases.flatMap { Self.matches(#""(\w+)""#, in: $0) })
        #expect(staged.count > 80)
        #expect(staged.contains("home") && !staged.contains("train"))

        var asked: Set<String> = []
        // The review walk, then the UI tests.
        asked.formUnion(Self.matches(#"-screen (\w+)"#, in: Self.uncommented(try Self.text("Scripts/screens.sh"))))
        for file in try Self.swift(in: "GymMaxxUITests") {
            asked.formUnion(Self.matches(#""-screen", "(\w+)""#, in: file))
        }
        // CI's own walk is outside ios/, where a test run there can't see it.
        if let walk = try? Self.text("../.github/v13c/screens.sh") {
            asked.formUnion(Self.matches(#"-screen (\w+)"#, in: Self.uncommented(walk)))
            let list = try #require(Self.matches(#"(?s)\nfor screen in (.*?); do"#, in: walk).first)
            let names = list.split { !$0.isLetter && !$0.isNumber }.map(String.init)
            #expect(names.count > 50)
            // The setup stop has no stage: it is what a new install opens on.
            asked.formUnion(names.filter { $0 != "setup" })
        }
        #expect(asked.count > 60)
        // The widgets' gallery takes its own names (WidgetGallery).
        let missing = asked.subtracting(staged).filter { !$0.hasPrefix("widgets") }
        #expect(missing.isEmpty, "No such screen: \(missing.sorted())")
    }

    // MARK: Reading the source

    /// `ios/`, found from this file, as `DesignLintTests` finds the app.
    private static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    private static func text(_ path: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    /// The Swift files in a folder, without their comment lines.
    private static func swift(in folder: String) throws -> [String] {
        try FileManager.default.contentsOfDirectory(at: root.appendingPathComponent(folder), includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
            .map { uncommented(try String(contentsOf: $0, encoding: .utf8)) }
    }

    /// Without the lines that are only a comment, in Swift or in a script.
    private static func uncommented(_ text: String) -> String {
        text.components(separatedBy: "\n").filter {
            let line = $0.trimmingCharacters(in: .whitespaces)
            return !line.hasPrefix("//") && !line.hasPrefix("# ")
        }.joined(separator: "\n")
    }

    /// What the pattern's one group matched, each time.
    private static func matches(_ pattern: String, in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
            Range($0.range(at: 1), in: text).map { String(text[$0]) }
        }
    }
}
#endif
