import Foundation
import Supabase

/// One coach on an athlete's team, as `get_team` returns them.
struct TeamMember: Decodable, Identifiable, Equatable {
    let coachId: String
    let relationship: String
    let name: String
    let title: String?
    let initials: String
    let avatarUrl: String?
    let permission: String
    let canEditAthleteWorkouts: Bool

    var id: String { coachId }
    var isHead: Bool { relationship == "head" }
    var roleName: String { isHead ? "Head coach" : "Assistant coach" }

    enum CodingKeys: String, CodingKey {
        case coachId = "coach_id"
        case relationship, name, title, initials, permission
        case avatarUrl = "avatar_url"
        case canEditAthleteWorkouts = "can_edit_athlete_workouts"
    }
}

enum CoachAccess: String, CaseIterable, Identifiable {
    case read, edit, admin
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
    /// The whole of it, for when the other choices aren't listed alongside.
    var summary: String {
        switch self {
        case .read:  return "Can see the plan and send messages."
        case .edit:  return "Can see the plan, send messages, and change workouts."
        case .admin: return "Can change workouts and invite other coaches."
        }
    }
    var detail: String {
        switch self {
        case .read:  return "Can see the plan and send messages."
        case .edit:  return "Can also add and change workouts."
        case .admin: return "Can also invite other coaches."
        }
    }
}

/// What the person looking at a coach's page may change. The server enforces the same rules.
struct TeamControls: Equatable {
    let role: Bool
    let access: Bool
    let editMine: Bool
    let remove: Bool
    let block: Bool
}

extension TeamControls {
    init(viewerId: String, athleteId: String, member: TeamMember, team: [TeamMember]) {
        let isAthlete = viewerId == athleteId
        let isSelf = viewerId == member.coachId
        let head = team.first(where: \.isHead)
        let managesOthers = head?.coachId == viewerId && !isSelf
        self.init(role: managesOthers || (isAthlete && head == nil),
                  access: managesOthers || isAthlete,
                  editMine: isAthlete,
                  remove: managesOthers || isAthlete || isSelf,
                  block: isAthlete)
    }
}

enum TeamAPI {
    enum Failure: Error { case notAllowed }

    static func team(athleteId: String) async throws -> [TeamMember] {
        try await Supa.shared.rpc("get_team", params: ["p_athlete_id": athleteId]).execute().value
    }

    static func setAccess(_ access: CoachAccess, coachId: String, athleteId: String) async throws {
        try await Supa.shared.rpc("set_coach_permission", params: [
            "p_coach_id": coachId, "p_athlete_id": athleteId, "p_permission": access.rawValue,
        ]).execute()
    }

    /// The previous head coach stays on as an assistant with Admin access.
    static func makeHead(coachId: String, athleteId: String) async throws {
        try await Supa.shared.rpc("set_coach_role", params: [
            "p_coach_id": coachId, "p_athlete_id": athleteId, "p_role": "head",
        ]).execute()
    }

    static func setCanEditMine(_ allowed: Bool, coachId: String) async throws {
        struct Params: Encodable { let p_coach_id: String; let p_allowed: Bool }
        try await Supa.shared.rpc("set_coach_can_edit_mine",
                                  params: Params(p_coach_id: coachId, p_allowed: allowed)).execute()
    }

    /// A refused delete returns no rows instead of an error, so check what came back.
    static func remove(coachId: String, athleteId: String) async throws {
        struct Row: Decodable { let coach_id: String }
        let rows: [Row] = try await Supa.shared.from("coach_athlete")
            .delete()
            .eq("coach_id", value: coachId)
            .eq("athlete_id", value: athleteId)
            .select("coach_id")
            .execute().value
        if rows.isEmpty { throw Failure.notAllowed }
    }
}
