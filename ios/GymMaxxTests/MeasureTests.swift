#if DEBUG
import Foundation
import ImageIO
import Testing
import UIKit
@testable import GymMaxx

/// The list you fill in: what counts as typed, and what Save hands over.
@MainActor
@Suite("Measure: the list")
struct MeasureFormTests {
    private func typed(_ text: String, _ row: MsrRow, _ units: BodyUnits = .imperial) -> MsrForm {
        var form = MsrForm(units: units)
        for key in text { form.press(String(key), in: row) }
        return form
    }

    @Test func theRowsComeInOrder() {
        let titles = MsrRow.all.map(\.title)
        #expect(titles == ["Body weight", "Waist", "Body fat", "Neck", "Shoulders", "Chest", "Left bicep", "Right bicep",
                           "Left forearm", "Right forearm", "Abdomen", "Hips", "Left thigh", "Right thigh", "Left calf", "Right calf"])
        #expect(MsrRow.weight.next == .site(.waist))
        #expect(MsrRow.site(.rightCalf).next == nil)
    }

    @Test func emptyRowsAreNeverSaved() {
        let none = MsrForm(units: .imperial)
        #expect(!none.hasNumbers)
        #expect(none.measurements.isEmpty)
        #expect(none.weightKg == nil)
        #expect(none.firstBad == nil)
        let one = typed("33.2", .site(.waist))
        #expect(one.hasNumbers)
        #expect(Set(one.measurements.keys) == [.waist])
        #expect(one.weightKg == nil)
    }

    @Test func numbersAreKeptInTheirOwnUnits() throws {
        let inches = try #require(typed("33.2", .site(.waist)).measurements[.waist])
        #expect(abs(inches - 33.2 * 2.54) < 0.000_1)
        #expect(typed("84.5", .site(.waist), .metric).measurements[.waist] == 84.5)
        // Body fat is a percent in either.
        #expect(typed("17.6", .site(.bodyFat)).measurements[.bodyFat] == 17.6)
        let kg = try #require(typed("183.8", .weight).weightKg)
        #expect(BodyFormat.one(BodyUnits.imperial.mass(kg)) == "183.8")
        #expect(MsrRow.site(.waist).symbol(.imperial) == "in")
        #expect(MsrRow.site(.waist).symbol(.metric) == "cm")
        #expect(MsrRow.weight.symbol(.metric) == "kg")
    }

    @Test func aTypoIsFoundBeforeSaving() {
        var form = typed("3", .site(.waist))
        #expect(form.isBad(.site(.waist)))
        #expect(form.firstBad == .site(.waist))
        #expect(form.measurements.isEmpty)
        // Deleting it empties the row again.
        form.press("⌫", in: .site(.waist))
        #expect(!form.hasNumbers)
        #expect(form.firstBad == nil)
        let nothingLeft = form.press("⌫", in: .site(.waist))
        #expect(!nothingLeft)
    }

    @Test func everythingTypedIsOneMoment() throws {
        let scratch = scratchDefaults()
        defer { scratch.defaults.removePersistentDomain(forName: scratch.name) }
        let body = BodyStore(defaults: scratch.defaults, units: .imperial, health: FakeBodyHealth())
        let form = MsrForm.sample(.imperial)
        #expect(form.firstBad == nil)
        #expect(form.measurements.count == BodySite.allCases.count)
        let now = Date.now
        let kg = try #require(form.weightKg)
        try #require(body.addWeight(kilograms: kg, at: now) != nil)
        #expect(body.addMeasurements(form.measurements, at: now).count == BodySite.allCases.count)
        #expect(Set(body.measurements.map(\.date)) == [now])
        #expect(body.latest?.date == now)
        // The new place reads back after a restart.
        let again = BodyStore(defaults: scratch.defaults, units: .imperial, health: FakeBodyHealth())
        let belly = try #require(again.latest(.abdomen))
        #expect(BodyFormat.one(BodyUnits.imperial.length(belly.value)) == "34.6")
    }
}

/// Progress photos: files on this phone only. Plain drawn pictures, in a
/// folder of their own.
@MainActor
@Suite("Progress photos")
struct BodyPhotoStoreTests {
    private func scratchFolder() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "photos-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    private func picture(_ width: CGFloat, _ height: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { c in
            UIColor.gray.setFill()
            c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    @Test func aPhotoIsKeptForItsDayAndOutOfBackups() throws {
        let folder = scratchFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = BodyPhotoStore(folder: folder)
        #expect(store.days.isEmpty)
        let made = try #require(BodyPhotoStore.prepare(picture(300, 400)))
        try store.save(made.jpeg, day: "2026-12-14")
        try store.save(made.jpeg, day: "2026-12-16")
        #expect(store.days == ["2026-12-16", "2026-12-14"])
        let values = try folder.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true)
        // A new launch finds them, newest first.
        let again = BodyPhotoStore(folder: folder)
        #expect(again.days == ["2026-12-16", "2026-12-14"])
        #expect(again.data("2026-12-14") == made.jpeg)
    }

    @Test func oneADayReplacedRemovedAndErased() throws {
        let folder = scratchFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = BodyPhotoStore(folder: folder)
        let first = try #require(BodyPhotoStore.prepare(picture(300, 400)))
        let second = try #require(BodyPhotoStore.prepare(picture(200, 200)))
        try store.save(first.jpeg, day: "2026-12-16")
        try store.save(second.jpeg, day: "2026-12-16")
        #expect(store.days == ["2026-12-16"])
        #expect(store.data("2026-12-16") == second.jpeg)
        try store.delete("2026-12-16")
        #expect(store.days.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: BodyPhotoStore.file("2026-12-16", in: folder).path(percentEncoded: false)))
        try store.save(first.jpeg, day: "2026-12-15")
        store.eraseAll()
        #expect(store.days.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)))
    }

    @Test func aPhotoIsMadeSmallerAndCarriesNoPlace() throws {
        let made = try #require(BodyPhotoStore.prepare(picture(3024, 4032)))
        #expect(made.image.size == CGSize(width: 1536, height: 2048))
        let source = try #require(CGImageSourceCreateWithData(made.jpeg as CFData, nil))
        let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        #expect(info?[kCGImagePropertyPixelHeight] as? Int == 2048)
        #expect(info?[kCGImagePropertyGPSDictionary] == nil)
    }

    @Test func daysReadTheSameInAnyCalendar() throws {
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = .current
        let day = try #require(BodyPhotoStore.date("2026-12-16"))
        #expect(BodyPhotoStore.key(day) == "2026-12-16")
        #expect(BodyPhotoStore.key(day, calendar: buddhist) == "2026-12-16")
        #expect(BodyPhotoStore.date("avatar") == nil)
    }

    @Test func testRunsKeepPhotosInMemory() throws {
        let store = BodyPhotoStore(folder: nil)
        try store.save(Data([1, 2, 3]), day: "2026-12-16")
        #expect(store.data("2026-12-16") == Data([1, 2, 3]))
        #expect(BodyPhotoStore.defaultFolder.path(percentEncoded: false).contains("Application Support"))
    }
}
#endif
