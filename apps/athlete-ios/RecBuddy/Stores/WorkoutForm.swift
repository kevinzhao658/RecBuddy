import Foundation
import Observation

/// One Add or Edit workout screen: its draft, and saving it.
@Observable @MainActor
final class WorkoutForm {
    typealias Save = (_ athleteId: String, _ draft: WorkoutDraft, _ workoutId: String?) async throws -> Void

    var draft: WorkoutDraft
    let athleteId: String
    /// Nil when adding.
    let editing: Workout?
    private(set) var busy = false
    private(set) var error: String?
    private let original: WorkoutDraft
    private let isOwn: Bool
    private let saveCall: Save
    private let deleteCall: (String) async throws -> Void

    init(athleteId: String, isOwn: Bool, day: String,
         save: @escaping Save = { try await WorkoutsAPI().save(athleteId: $0, draft: $1, workoutId: $2) }) {
        self.athleteId = athleteId; self.isOwn = isOwn; editing = nil
        original = WorkoutDraft(newOn: day); draft = original
        saveCall = save; deleteCall = { _ in }
    }

    init(isOwn: Bool, editing: Workout,
         save: @escaping Save = { try await WorkoutsAPI().save(athleteId: $0, draft: $1, workoutId: $2) },
         delete: @escaping (String) async throws -> Void = { try await WorkoutsAPI().delete(id: $0) }) {
        athleteId = editing.athleteId; self.isOwn = isOwn; self.editing = editing
        original = WorkoutDraft(editing: editing); draft = original
        saveCall = save; deleteCall = delete
    }

    var isChanged: Bool { draft != original }

    var saveLabel: String {
        if editing != nil { return "Save" }
        return draft.days.count == 1 ? "Add" : "Add \(draft.days.count)"
    }

    /// True once saved. On failure the draft stays as it was typed.
    func save() async -> Bool {
        await run("Couldn't save the workout. Try again.") {
            try await saveCall(athleteId, draft, editing?.id)
        }
    }

    func delete() async -> Bool {
        guard let editing else { return false }
        return await run("Couldn't delete the workout. Try again.") { try await deleteCall(editing.id) }
    }

    private func run(_ failure: String, _ work: () async throws -> Void) async -> Bool {
        guard !busy else { return false }
        busy = true; error = nil; defer { busy = false }
        do {
            try await work()
            return true
        } catch WorkoutError.notAllowed {
            error = refusal
        } catch WorkoutError.invalid(let reason) {
            error = reason
        } catch {
            self.error = failure
        }
        return false
    }

    private var refusal: String {
        guard let editing else { return "You can't add workouts to this plan." }
        let base = "You can't change this workout."
        guard let name = editing.createdByName, let byCoach = editing.createdByCoach else { return base }
        return "\(base) \(name) \(byCoach ? "planned" : "added") it."
    }
}
