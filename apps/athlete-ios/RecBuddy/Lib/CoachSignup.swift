import Foundation
import Supabase

/// Becoming a coach, through the same server function the website uses. It needs
/// a signed-in account with a confirmed email, so there's no human check.
enum CoachSignup {
    struct Refused: LocalizedError { let message: String; var errorDescription: String? { message } }

    private struct Body: Encodable {
        let sso = true
        let specialties: [String]
        let organization, website, bio: String?
        let listed: Bool
        init(_ p: CoachProfile) {
            let s = p.saved
            specialties = s.specialties; organization = s.organization; website = s.website; bio = s.bio
            listed = s.listed
        }
    }

    /// Adds coaching to the signed-in account.
    static func addCoaching(_ profile: CoachProfile) async throws {
        do {
            try await Supa.shared.functions.invoke("coach-signup", options: FunctionInvokeOptions(body: Body(profile)))
        } catch let FunctionsError.httpError(_, data) {
            let said = (try? JSONDecoder().decode([String: String].self, from: data))?["error"]
            throw Refused(message: said ?? "We couldn't set up your coaching. Please try again.")
        } catch {
            throw Refused(message: "We couldn't reach RecBuddy. Check your connection and try again.")
        }
    }
}

extension CoachProfile {
    /// The answers as kept on a new account until its email is confirmed.
    var waiting: AnyJSON {
        let s = saved
        func text(_ t: String?) -> AnyJSON { t.map(AnyJSON.string) ?? .null }
        return ["specialties": .array(s.specialties.map(AnyJSON.string)), "organization": text(s.organization),
                "website": text(s.website), "bio": text(s.bio), "listed": .bool(s.listed)]
    }

    /// Nil when the account didn't sign up to coach.
    init?(waiting metadata: [String: AnyJSON]) {
        guard let kept = metadata["coaching"]?.objectValue else { return nil }
        let picked = Set((kept["specialties"]?.arrayValue ?? []).compactMap { $0.stringValue.flatMap(Specialty.init) })
        guard !picked.isEmpty else { return nil }
        func text(_ key: String) -> String { kept[key]?.stringValue ?? "" }
        self.init(specialties: picked, organization: text("organization"), website: text("website"),
                  bio: text("bio"), listed: kept["listed"]?.boolValue ?? false)
    }
}
