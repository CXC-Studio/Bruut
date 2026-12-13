import Foundation

/// Presence is distinct from qualification. Store unfinished work without
/// pretending a lift had a zero-rep set. A nil log field means legacy/unknown.
nonisolated struct LiftAttempt: Hashable, Codable, Sendable {
    let name: String
    let request: LiftPrescription
    let skipped: Bool
    let replacedBy: String?
    let done: [UUID]
    let removed: [UUID]
    let extra: [UUID]
    let edited: [UUID]

    init(name: String, request: LiftPrescription, rows: [SetEntry], skipped: Bool, replacedBy: String? = nil) {
        self.name = name
        self.request = request
        self.skipped = skipped
        self.replacedBy = replacedBy
        let planned = Set(request.targets.map(\.id))
        let present = Set(rows.map(\.id))
        done = rows.filter(\.done).map(\.id)
        removed = request.targets.map(\.id).filter { !present.contains($0) }
        extra = rows.map(\.id).filter { !planned.contains($0) }
        edited = rows.filter { $0.edited == true }.map(\.id)
    }
}
