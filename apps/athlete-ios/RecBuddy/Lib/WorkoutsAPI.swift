import Foundation
import Supabase

enum WorkoutError: Error, Equatable {
    /// The server's rules say this person can't change this workout.
    case notAllowed
    /// The server's own words for text that doesn't fit, such as a long title.
    case invalid(String)
}

/// Adding, changing, and deleting planned workouts.
struct WorkoutsAPI {
    var client: SupabaseClient = Supa.shared

    private struct SaveParams: Encodable {
        let p_athlete_id: String
        let p_days: [String]
        let p_fields: [String: AnyJSON]
        let p_workout_id: String?
    }

    /// All or nothing: every day is saved, or none is.
    func save(athleteId: String, draft: WorkoutDraft, workoutId: String?) async throws {
        do {
            try await client.rpc("save_workout", params: SaveParams(
                p_athlete_id: athleteId, p_days: draft.days.sorted(),
                p_fields: draft.fields, p_workout_id: workoutId)).execute()
        } catch let error as PostgrestError
            where error.code == "42501" || error.message.contains("can't change this workout")
                || error.message.contains("can't add to this plan") {
            throw WorkoutError.notAllowed
        } catch let error as PostgrestError where error.code == "23514"
            && !error.message.contains("check constraint") { // Postgres's own wording isn't for people
            throw WorkoutError.invalid(error.message)
        }
    }

    /// The server hides a refused delete instead of raising, so ask what went.
    func delete(id: String) async throws {
        struct Row: Decodable { let id: String }
        let gone: [Row] = try await client.from("workouts").delete().eq("id", value: id).select("id").execute().value
        if gone.isEmpty { throw WorkoutError.notAllowed }
    }
}

extension Workout {
    /// The server decides; a finished workout is always locked, even before a
    /// reload brings the server's new answer.
    var isEditable: Bool { canEdit == true && status != "done" }

    /// "Planned by Dani Brooks" or "Added by Maya". Nil when nobody recorded it.
    func attribution(isOwn: Bool) -> String? {
        guard let createdByCoach else { return nil }
        if !createdByCoach, isOwn { return "Added by you" }
        guard let name = createdByName else { return nil }
        return createdByCoach ? "Planned by \(name)"
            : "Added by \(name.split(separator: " ").first.map(String.init) ?? name)"
    }
}
