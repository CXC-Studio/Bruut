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
        // Independent decimal arithmetic on Health Canada's published adult equations.
        // https://www.canada.ca/en/health-canada/services/food-nutrition/healthy-eating/dietary-reference-intakes/tables/equations-estimate-energy-requirement.html#a4
        // Bands use representative prediction errors from NASEM 2023, table 5-8,
        // with BRUUT's outward rounding to 50 kcal/day.
        let cases: [(TDEE.Sex, TDEE.Activity, Int, Double, Double, Double, ClosedRange<Int>)] = [
            (.male,   .inactive, 19, 176.5,  81.25, 2840.175,  2450...3200),
            (.male,   .low,      35, 169,    74,    2710.68,   2350...3100),
            (.male,   .active,   55, 196.4,  99.2,  3267.970,  2900...3650),
            (.male,   .very,     71, 181,    84.9,  3161.039,  2800...3550),
            (.female, .inactive, 21, 165,    61.5,  2101.655,  1850...2350),
            (.female, .low,      44, 162.3,  65.3,  2131.252,  1850...2400),
            (.female, .active,   61, 154.1,  54.2,  1959.282,  1700...2250),
            (.female, .very,     78, 165.75, 67.85, 2320.5985, 2050...2600),
            (.male,   .low,      29, 165, 65, 2608, 2250...2950),
            (.female, .low,      45, 159, 52, 1941, 1700...2200)
        ]
        for (sex, activity, age, cm, kg, expected, range) in cases {
            let label = "\(sex) \(activity)"
            guard let value = TDEE(adultConfirmed: true, age: age, sex: sex,
                                   activity: activity, heightCm: cm, weightKg: kg) else {
                throw Failure("Rejected valid \(label) fixture")
            }
            try check(abs(value.estimatedKcal - expected) < 1e-7, "Equation mismatch for \(label)")
            try check(value.range == range, "Range mismatch for \(label)")
        }
        print("PASS  Eight adult equations and rounded ranges")
    }

    private static func eligibility() throws {
        func estimate(adult: Bool = true, age: Int? = 30,
                      sex: TDEE.Sex? = .female, activity: TDEE.Activity? = .active,
                      cm: Double? = 170, kg: Double? = 70) -> TDEE? {
            TDEE(adultConfirmed: adult, age: age, sex: sex,
                 activity: activity, heightCm: cm, weightKg: kg)
        }
        try check(estimate(adult: false) == nil, "Adult access bypass")
        try check(estimate(sex: nil) == nil && estimate(activity: nil) == nil, "Missing category")
        for year in [nil, -1, 13, 17, 18, 101, Int.max] {
            try check(estimate(age: year) == nil, "Unsupported age")
        }
        for value: Double? in [nil, .infinity, -.infinity, .nan, -1, 0, 34.99, 251] {
            try check(estimate(kg: value) == nil, "Invalid weight")
            try check(estimate(cm: value) == nil, "Invalid height")
        }
        try check(estimate(cm: 119.9) == nil && estimate(cm: 230.1) == nil, "Height bounds")
        try check(estimate(age: 100, cm: 120, kg: 35) != nil, "Inclusive bounds")
        try check(estimate(age: 19, cm: 230, kg: 250) != nil, "Inclusive bounds")
        try check(TDEE.measurement(" 70,25 ") == 70.25 && TDEE.measurement("70.25") == 70.25, "Decimal input")
        for input in ["", ".", "70.", ".3", "1,00.25", "5e1", "0x40", "-45", "NaN", "65 kg"] {
            try check(TDEE.measurement(input) == nil, "Accepted malformed measurement \(input)")
        }
        print("PASS  Adult access and age limits, missing inputs, bounds and decimal parsing")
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
