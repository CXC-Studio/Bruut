#if DEBUG
import Foundation
import Testing
@testable import GymMaxx

@MainActor
struct SavedWorkoutEraseTests {
    @Test(arguments: [true, false])
    func fullEraseRemovesAllRecoveryCopies(withActiveWorkout: Bool) throws {
        let fm = FileManager.default
        let folder = fm.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try fm.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: folder) }

        let copies = ["workout-in-progress-unreadable-1.json", "workout-in-progress-unreadable-1770000000.json"]
        let active = withActiveWorkout ? ["workout-in-progress.json"] : []
        let unrelated = ["other.json", "workout-in-progress-unreadable-notes.json", "workout-in-progress-unreadable-2.txt"]
        for name in copies + active + unrelated {
            try Data([0xff]).write(to: folder.appending(path: name))
        }

        SavedWorkout.eraseAll(in: folder)
        SavedWorkout.eraseAll(in: folder)
        let remaining = try fm.contentsOfDirectory(atPath: folder.path)
        #expect(Set(remaining) == Set(unrelated))
    }
}
#endif
