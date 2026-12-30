import Foundation
import Supabase

/// An invite code this coach made that nobody has used yet. Codes last 14 days.
struct WaitingInvite: Decodable, Identifiable, Equatable {
    let id: String
    let code: String
    let athleteName: String?
    let expiresAt: String
    enum CodingKeys: String, CodingKey {
        case id, code
        case athleteName = "athlete_name"
        case expiresAt = "expires_at"
    }

    var name: String {
        let n = athleteName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return n.isEmpty ? "Unnamed athlete" : n
    }

    func expiry(now: Date = Date(), calendar: Calendar = .current) -> String? {
        let whole = expiresAt.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
        guard let end = ISO8601DateFormatter().date(from: whole),
              let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                                 to: calendar.startOfDay(for: end)).day else { return nil }
        if end <= now { return "Expired" }
        switch days {
        case ...0: return "Expires today"
        case 1: return "Expires tomorrow"
        default: return "Expires in \(days) days"
        }
    }

    static func message(code: String) -> String { "Join me on RecBuddy. Your invite code is \(code)." }
}

enum WaitingInvitesAPI {
    /// The server only returns this coach's own codes. Soonest to expire first.
    static func mine() async throws -> [WaitingInvite] {
        try await Supa.shared.from("invites").select("id, code, athlete_name, expires_at")
            .is("consumed_at", value: nil).gt("expires_at", value: ISO8601DateFormatter().string(from: Date()))
            .order("expires_at").execute().value
    }

    static func delete(_ id: String) async throws {
        try await Supa.shared.from("invites").delete().eq("id", value: id).is("consumed_at", value: nil).execute()
    }
}
