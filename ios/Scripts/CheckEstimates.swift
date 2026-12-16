// Compile from ios/ with the two real model files. No Xcode or dependencies required.
// swiftc -swift-version 6 GymMaxx/Model/TDEE.swift GymMaxx/Model/ManualEntry.swift Scripts/CheckEstimates.swift -o /tmp/check-estimates
// /tmp/check-estimates
import Foundation

@main
struct CheckEstimates {
    private struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ message: String) { description = message }
    }

    static func main() {
        do {
            try equations()
            try eligibility()
            try manualJournal()
            print("PASS  All estimate and manual log checks")
        } catch {
            FileHandle.standardError.write(Data("FAIL  \(error)\n".utf8))
            exit(1)
        }
    }

    private static func check(_ condition: Bool, _ label: String) throws {
        guard condition else { throw Failure(label) }
    }

    private static func equations() throws {
        // Mifflin-St Jeor by hand, times the standard activity factor:
        // 10 x kg + 6.25 x cm - 5 x years, + 5 for men, - 161 for women.
        let cases: [(TDEE.Sex, TDEE.Activity, Int, Double, Double, Double, Int)] = [
            (.male,   .sedentary, 19, 176.5,  81.25, 2190.75,      2190),
            (.male,   .light,     35, 169,    74,    2236.09375,   2240),
            (.male,   .moderate,  55, 196.4,  99.2,  3021.725,     3020),
            (.male,   .very,      71, 181,    84.9,  2812.18125,   2810),
            (.male,   .extra,     29, 165,    65,    2928.375,     2930),
            (.female, .sedentary, 21, 165,    61.5,  1656.3,       1660),
            (.female, .light,     44, 162.3,  65.3,  1768.765625,  1770),
            (.female, .moderate,  61, 154.1,  54.2,  1610.64375,   1610),
            (.female, .very,      78, 165.75, 67.85, 2006.9296875, 2010),
            (.female, .extra,     45, 159,    52,    2142.725,     2140)
        ]
        for (sex, activity, age, cm, kg, expected, shown) in cases {
            let label = "\(sex) \(activity)"
            guard let value = TDEE(age: age, sex: sex, activity: activity, heightCm: cm, weightKg: kg) else {
                throw Failure("Rejected valid \(label) fixture")
            }
            try check(abs(value.maintenance - expected) < 1e-7, "Equation mismatch for \(label)")
            try check(value.kcal(.maintain) == shown, "Rounding mismatch for \(label)")
        }
        // Katch-McArdle: 370 + 21.6 x 64 kg lean, x 1.55.
        guard let lean = TDEE(age: 30, sex: nil, activity: .moderate, heightCm: 180, weightKg: 80, bodyFat: 20) else {
            throw Failure("Rejected valid lean mass fixture")
        }
        try check(abs(lean.maintenance - 2716.22) < 1e-7 && lean.formula == .katch, "Lean mass equation mismatch")
        print("PASS  Both energy equations at every activity level")
    }

    private static func eligibility() throws {
        func estimate(age: Int? = 30, cm: Double? = 170, kg: Double? = 70) -> TDEE? {
            TDEE(age: age, sex: .female, activity: .moderate, heightCm: cm, weightKg: kg)
        }
        for year in [nil, -1, 13, 17, 101, Int.max] {
            try check(estimate(age: year) == nil, "Unsupported age")
        }
        for value: Double? in [nil, .infinity, -.infinity, .nan, -1, 0, 34.99, 251] {
            try check(estimate(kg: value) == nil, "Invalid weight")
            try check(estimate(cm: value) == nil, "Invalid height")
        }
        try check(estimate(cm: 119.9) == nil && estimate(cm: 230.1) == nil, "Height bounds")
        try check(estimate(age: 100, cm: 120, kg: 35) != nil, "Inclusive bounds")
        try check(estimate(age: 18, cm: 230, kg: 250) != nil, "Inclusive bounds")
        try check(TDEE.measurement(" 70,25 ") == 70.25 && TDEE.measurement("70.25") == 70.25, "Decimal input")
        for input in ["", ".", "70.", ".3", "1,00.25", "5e1", "0x40", "-45", "NaN", "65 kg"] {
            try check(TDEE.measurement(input) == nil, "Accepted malformed measurement \(input)")
        }
        print("PASS  Age limits, missing inputs, bounds and decimal parsing")
    }

    private static func manualJournal() throws {
        let fm = FileManager.default
        let folder = fm.temporaryDirectory.appendingPathComponent("bruut-check-\(UUID())", isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: folder) }
        let journal = ManualJournal(directory: folder)
        let file = folder.appendingPathComponent("sets.json")
        let date = Date(timeIntervalSince1970: 1_720_000_000)
        func entry(_ load: String, reps: String = "8", name: String = " Row ", unit: String = "kg") -> ManualEntry? {
            ManualEntry(exercise: name, reps: reps, load: load, unit: unit, date: date)
        }

        for load in ["-1", "1.0001", "2,3.4", "12e3", "NaN", "100000", "12 kg"] {
            try check(entry(load) == nil, "Accepted malformed manual load \(load)")
        }
        for reps in ["", "0", "-1", "+8", "1.5", "10000", "eight"] {
            try check(entry("12", reps: reps) == nil, "Accepted malformed reps \(reps)")
        }
        for name in ["  ", "A\nB", String(repeating: "x", count: 81)] {
            try check(entry("12", name: name) == nil, "Accepted invalid exercise")
        }
        try check(entry("12", unit: "oz") == nil, "Accepted unsupported unit")
        guard let a = entry("27.5", unit: "lb"), let b = entry("12,125"), let c = entry(""),
              let d = entry("0"), let e = entry("0.001") else { throw Failure("Valid manual entry rejected") }
        try check(a.exercise == "Row" && a.load == Decimal(275) / 10, "Name or decimal pounds")
        try check(b.load == Decimal(12125) / 1000 && e.load == Decimal(1) / 1000, "Decimal precision")
        try check(c.load == nil && d.load == 0, "Missing and zero weights must stay distinct")
        let entries = [a, b, c, d, e]
        try check(try journal.read().isEmpty, "New journal should be empty")
        let original = try journal.snapshot()
        let saved = try journal.write(entries, replacing: original)
        try check(try ManualJournal(directory: folder).read() == entries, "Reopened journal lost data")
        do {
            try journal.write([], replacing: original)
            throw Failure("A stale deletion replaced a newer journal")
        } catch let conflict as CocoaError where conflict.code == .fileWriteFileExists {}
        let edited = try journal.write([b, c], replacing: saved)
        try check(try journal.read() == [b, c], "Individual deletions failed")
        try journal.write([], replacing: edited)
        do {
            try journal.write(entries, replacing: original)
            throw Failure("An old empty view restored erased entries")
        } catch let conflict as CocoaError where conflict.code == .fileWriteFileExists {}
        try check(!fm.fileExists(atPath: file.path), "Empty write left a journal file")

        let corrupt = Data("{broken".utf8)
        try corrupt.write(to: file)
        do {
            _ = try journal.read()
            throw Failure("Corrupt file was accepted as an empty or valid log")
        } catch is DecodingError {
            try check(try Data(contentsOf: file) == corrupt, "Failed read changed the journal")
        }
        try journal.erase()
        try check(!fm.fileExists(atPath: file.path), "Explicit erase failed")
        try journal.erase()
        try check(try journal.read().isEmpty, "Repeated erase failed")
        print("PASS  Manual validation, exact decimal round trips, save, reopen, delete and corrupt read preservation")
    }
}
