import Foundation
import Supabase

/// A coaching link waiting for this person's answer. Nothing is shared until they accept.
struct LinkRequest: Decodable, Identifiable, Equatable {
    let id: String
    /// "athlete": a coach asks to coach me. "athlete_ask": an athlete wants me as
    /// their coach. "co_coach": a coach invites me onto an athlete's team.
    let kind: String
    let coachId: String
    let athleteId: String
    let relationship: String    // "head" | "assistant"
    let requesterName: String
    let athleteName: String
    var requesterInitials: String? = nil
    var requesterAvatarUrl: String? = nil
    enum CodingKeys: String, CodingKey {
        case id, kind, relationship
        case coachId = "coach_id"
        case athleteId = "athlete_id"
        case requesterName = "requester_name"
        case athleteName = "athlete_name"
        case requesterInitials = "requester_initials"
        case requesterAvatarUrl = "requester_avatar_url"
    }
}

enum LinkRequestText {
    static func title(_ r: LinkRequest) -> String {
        r.relationship == "head" ? "\(r.requesterName) wants to be your head coach" : "\(r.requesterName) wants to coach you"
    }

    /// One line for the Today banner, or nil when nothing is waiting.
    static func banner(_ rows: [LinkRequest]) -> String? {
        switch rows.count {
        case 0: return nil
        case 1: return "\(rows[0].requesterName) wants to coach you"
        default: return "\(rows.count) coaches want to coach you"
        }
    }

    /// Under the requester's name, on a coach's list.
    static func coachLine(_ r: LinkRequest) -> String {
        r.kind == "co_coach" ? "Invited you to coach \(r.athleteName)" : "Wants you as their coach"
    }

    static func forAthlete(_ rows: [LinkRequest]) -> [LinkRequest] { rows.filter { $0.kind == "athlete" } }
    static func forCoach(_ rows: [LinkRequest]) -> [LinkRequest] { rows.filter { ["athlete_ask", "co_coach"].contains($0.kind) } }
}

enum LinkRequestsAPI {
    static func all() async throws -> [LinkRequest] { try await Supa.shared.rpc("my_link_requests").execute().value }
    static func mine() async throws -> [LinkRequest] { LinkRequestText.forAthlete(try await all()) }
    static func forCoach() async throws -> [LinkRequest] { LinkRequestText.forCoach(try await all()) }

    static func respond(_ id: String, accept: Bool) async throws {
        struct Params: Encodable { let p_id: String; let p_accept: Bool }
        try await Supa.shared.rpc("respond_link_request", params: Params(p_id: id, p_accept: accept)).execute()
    }
}
