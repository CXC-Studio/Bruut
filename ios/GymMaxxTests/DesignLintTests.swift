import Foundation
import Testing

/// Guardrails for the board language (design-system.md §9.4). They read the
/// app's Swift sources from disk (found from this file's `#filePath`, so
/// they run where the repository is checked out, as on CI) and count
/// patterns line by line, skipping comment lines.
///
/// Two kinds of check:
/// - **Never**: things that must not come back (old card styles, banned
///   components, haptics outside `Feel`, the system segmented picker, a
///   solid state slab). The limit is zero.
/// - **Ratchet**: literal type sizes in feature code. The limits are the
///   counts when the lint was written (2 Dec 2026). A change may lower a
///   count, and should then lower its limit here; it may never raise one.
///   Use the named steps (`.displayHero`, `.numeralRow`, …) instead.
///
/// Coral has an explicit allow-list: the one place in each file that may
/// use `Sprint.coral` directly, and why. The screens' one action goes
/// through the kit (`ActionButton`, `.sprint(.primary)`), which lives in
/// DesignSystem and isn't scanned.
struct DesignLintTests {
    /// The app target's sources: `ios/GymMaxx`.
    private static let appRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("GymMaxx")

    /// Every `.swift` file under `ios/GymMaxx/<folder>`, as (path relative
    /// to `ios/GymMaxx`, its lines without comment lines).
    private static func sources(_ folders: [String]) -> [(path: String, lines: [String])] {
        var out: [(String, [String])] = []
        let fm = FileManager.default
        for folder in folders {
            let dir = appRoot.appendingPathComponent(folder)
            guard let walker = fm.enumerator(at: dir, includingPropertiesForKeys: nil) else { continue }
            for case let url as URL in walker where url.pathExtension == "swift" {
                guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
                let lines = text.components(separatedBy: "\n").filter {
                    !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//")
                }
                let relative = url.path.replacingOccurrences(of: appRoot.path + "/", with: "")
                out.append((relative, lines))
            }
        }
        return out
    }

    /// How many times `pattern` (a regular expression) matches, per file.
    private static func counts(_ pattern: String, in files: [(path: String, lines: [String])]) -> [String: Int] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [:] }
        var out: [String: Int] = [:]
        for file in files {
            var n = 0
            for line in file.lines {
                n += regex.numberOfMatches(in: line, range: NSRange(line.startIndex..., in: line))
            }
            if n > 0 { out[file.path] = n }
        }
        return out
    }

    private static let screens = ["Features", "Components", "App"]

    @Test func theSourcesAreThere() {
        let files = Self.sources(Self.screens)
        // Without this the other checks would pass on nothing.
        #expect(files.count > 50)
    }

    // MARK: Never

    @Test func noOldCardStylesOrBannedComponents() {
        let files = Self.sources(Self.screens)
        let found = Self.counts(#"\.panel\(\)|\bListCard\b|\bStatCard\b|\bStatCardRow\b|\bHeroBackground\b|\bScreenHeader\b|\bGlowProgressBar\b|\.card\("#, in: files)
        let none: [String: Int] = [:]
        #expect(found == none)
    }

    @Test func hapticsGoThroughFeel() {
        let found = Self.counts(#"\.sensoryFeedback\("#, in: Self.sources(Self.screens))
        let none: [String: Int] = [:]
        #expect(found == none)
    }

    @Test func noSystemSegmentedPicker() {
        // A value switch inside a board is the kit's SegmentedTrack.
        let found = Self.counts(#"pickerStyle\(\.segmented\)"#, in: Self.sources(Self.screens))
        let none: [String: Int] = [:]
        #expect(found == none)
    }

    @Test func noSolidStateSlabs() {
        // State is a word in its colour with one mark, never a fill
        // (Ink + the closing ring). A full-strength green, gold or amber
        // background is a slab; tints at an opacity are washes and fine.
        let found = Self.counts(#"\.background\(\s*Sprint\.(done|gold|amber|green|positive|warning)\s*[,)]"#,
                                in: Self.sources(Self.screens))
        let none: [String: Int] = [:]
        #expect(found == none)
    }

    @Test func numbersStandUpright() {
        let found = Self.counts(#"slanted:\s*true"#, in: Self.sources(Self.screens))
        let none: [String: Int] = [:]
        #expect(found == none)
    }

    // MARK: Coral

    /// The only files that may name `Sprint.coral` outside the kit, with
    /// how many times, and why.
    private static let coralAllowed: [String: Int] = [
        // The BRUUT wordmark (the brand mark, never a fill) and the cold
        // launch's one soft bloom behind it (at most 18%, gone with Home).
        "Components/Splash.swift": 2,
        // The number pad's go key: the pad's one action while it is up.
        "Components/Shared.swift": 1,
        // The water card's quick add: that card's one action.
        "Features/Water/WaterCard.swift": 1,
        // The tracker's primary quick-add preset: the screen's one action.
        "Features/Water/WaterTrackerView.swift": 1,
        // AlarmKit's alert tint for the rest alarm (a system surface).
        "App/RestAlarm.swift": 1,
    ]

    @Test func coralOnlyWhereAllowed() {
        let found = Self.counts(#"Sprint\.coral(?![A-Za-z])"#, in: Self.sources(Self.screens))
        var over: [String: Int] = [:]
        for (path, n) in found where n > (Self.coralAllowed[path] ?? 0) { over[path] = n }
        let none: [String: Int] = [:]
        #expect(over == none)
    }

    // MARK: Ratchet

    /// Literal type sizes in feature code when the lint was written. Only
    /// ever lower these.
    private static let literalLimits: [(name: String, pattern: String, limit: Int)] = [
        (".display(<n>)", #"\.display\(\d"#, 27),
        (".numeral(<n>)", #"\.numeral\(\d"#, 48),
        (".system(size:)", #"\.system\(size:"#, 97),
    ]

    @Test func literalTypeSizesOnlyGoDown() {
        let files = Self.sources(["Features"])
        for rule in Self.literalLimits {
            let total = Self.counts(rule.pattern, in: files).values.reduce(0, +)
            #expect(total <= rule.limit, "\(rule.name): \(total) in Features, limit \(rule.limit)")
        }
    }
}
