import Foundation
import Supabase

/// Becoming a coach, through the same server function the website uses. Every
/// new coach passes the human check first.
enum CoachSignup {
    struct Refused: LocalizedError { let message: String; var errorDescription: String? { message } }

    private struct Body: Encodable {
        var sso: Bool?
        var name, email, password: String?
        let specialties: [String]
        let organization, website, bio: String?
        let listed: Bool
        let captchaToken: String
        init(_ p: CoachProfile, token: String) {
            let s = p.saved
            specialties = s.specialties; organization = s.organization; website = s.website; bio = s.bio
            listed = s.listed; captchaToken = token
        }
    }
    private struct Reply: Decodable { let promoted: Bool? }

    /// Adds coaching to the signed-in account.
    static func addCoaching(_ profile: CoachProfile, token: String) async throws {
        var body = Body(profile, token: token); body.sso = true
        _ = try await send(body)
    }

    /// Creates a coach account. True when the email already had an account,
    /// which now coaches too and needs no confirmation email.
    static func create(name: String, email: String, password: String, _ profile: CoachProfile, token: String) async throws -> Bool {
        var body = Body(profile, token: token); body.name = name; body.email = email; body.password = password
        return try await send(body).promoted ?? false
    }

    private static func send(_ body: Body) async throws -> Reply {
        do {
            return try await Supa.shared.functions.invoke("coach-signup", options: FunctionInvokeOptions(body: body))
        } catch let FunctionsError.httpError(_, data) {
            let said = (try? JSONDecoder().decode([String: String].self, from: data))?["error"]
            throw Refused(message: said ?? "We couldn't set up your coaching. Please try again.")
        } catch {
            throw Refused(message: "We couldn't reach RecBuddy. Check your connection and try again.")
        }
    }
}
