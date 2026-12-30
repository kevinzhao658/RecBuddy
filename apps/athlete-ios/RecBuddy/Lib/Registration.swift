import Foundation
import Supabase

/// A first Apple or Google sign-in creates an account without asking anything.
/// These people answer the sign-up questions before they see the app.
enum Registration {
    /// A new account counts as new for this long after it's created.
    static let newAccountWindow: TimeInterval = 15 * 60

    /// Accounts from before keep going straight in, even with nothing answered.
    static func isPending(_ profile: Profile, createdAt: Date, metadata: [String: AnyJSON], now: Date = .now) -> Bool {
        guard !profile.coachAccess, profile.experienceLevel == nil, profile.primaryGoal == nil,
              metadata["coaching"]?.objectValue == nil else { return false }
        return isMarked(metadata) || now.timeIntervalSince(createdAt) < newAccountWindow
    }

    /// Kept on the account, so the questions come back if they leave partway through.
    static func isMarked(_ metadata: [String: AnyJSON]) -> Bool { metadata["registering"]?.boolValue == true }

    static func mark() async {
        _ = try? await Supa.shared.auth.update(user: UserAttributes(data: ["registering": true]))
    }

    /// Clears the mark, which also makes SessionStore load the account again and open the app.
    static func finish() async throws {
        try await Supa.shared.auth.update(user: UserAttributes(data: [
            "registering": .null, "terms_accepted_at": .string(ISO8601DateFormatter().string(from: Date()))]))
    }

    /// The name Apple or Google gave. Without one, the server uses the start of
    /// the email, which isn't worth suggesting.
    static func suggestedName(_ profile: Profile) -> String {
        profile.name == profile.email.split(separator: "@").first.map(String.init) ? "" : profile.name
    }
}
