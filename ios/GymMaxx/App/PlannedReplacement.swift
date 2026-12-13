import Foundation

extension WorkoutSession {
    /// Offer the missing slot itself. An extra, a drop and a previously logged
    /// set are never repurposed to close a gap in the prescription.
    func missingTarget(for exercise: Lift) -> (number: Int, id: UUID)? {
        guard isActive, canLog(exercise.id), !skipped.contains(exercise.id), let request = prescriptions[exercise.id],
              request.stopped != true, !request.temporary, request.hasCurrentStation,
              request.exerciseID == exercise.exerciseID, request.occurrence == exercise.id,
              request.displayUnit == Units.current.rawValue,
              let rows = sets[exercise.id], rows.count < 100 else { return nil }
        let ids = request.targets.map(\.id)
        guard Set(ids).count == ids.count,
              Set(rows.map(\.id)).count == rows.count else { return nil }
        let occupied = Set(sets.values.flatMap { $0.map(\.id) } +
                           drops.values.flatMap { $0.map(\.id) } +
                           warmupSets.values.flatMap { $0.map(\.id) })
        for (index, id) in ids.enumerated() where !occupied.contains(id) {
            guard !prescriptions.contains(where: { other, prescription in
                other != exercise.id && prescription.targets.contains { $0.id == id }
            }) else { continue }
            return (index + 1, id)
        }
        return nil
    }

    /// Recheck at tap time. Appending keeps earlier row numbers, timers,
    /// record associations and Undo intact. Target position follows the ID.
    func replacePlannedSet(_ id: UUID, for exercise: Lift) {
        guard let missing = missingTarget(for: exercise), missing.id == id,
              let request = prescriptions[exercise.id], var list = sets[exercise.id] else { return }
        let n = request.targets[missing.number - 1].numbers
        let past = request.program && request.rangeKey == nil ? [] :
            LiftHistory.previousRows(for: exercise, program: request.rangeProgram, key: request.rangeKey)
        let rows = past.filter { $0.targetPosition == missing.number - 1 }
        let previous = rows.count == 1 ? rows.first : nil
        var added = SetEntry(id: id, weight: n.weight, reps: n.reps, prevWeight: previous?.weight ?? 0,
                             prevReps: previous?.reps ?? 0, repsRight: n.repsRight, prevRight: previous?.repsRight)
        added.previousDate = previous?.date
        added.replacementFor = id
        clearRestore()
        list.append(added)
        sets[exercise.id] = list
        if lift.id == exercise.id, currentSets[safe: activeSet]?.done != false {
            activeSet = list.count - 1
            field = firstField
        }
        saveNow()
    }
}
