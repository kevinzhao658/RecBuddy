import AuthenticationServices
import CryptoKit
import Foundation
import Supabase
import UIKit

/// Google and Apple sign-in. Each opens the same account as the email and
/// password when the provider's verified email matches it (Supabase links
/// them), and Settings can connect one to the account by hand.
/// Apple runs natively (Apple's sheet, then the ID token goes to Supabase);
/// Google runs Supabase's OAuth flow in an in-app browser sheet.
enum SignInProvider: String, CaseIterable, Identifiable {
    case apple, google
    var id: String { rawValue }
    var label: String { self == .apple ? "Apple" : "Google" }
    var supabase: Provider { self == .apple ? .apple : .google }
}

/// Pure rules, kept apart from the UI so tests can cover them.
enum SignInMethods {
    /// Providers linked to the account, in display order.
    static func linked(_ identities: [UserIdentity]) -> [SignInProvider] {
        SignInProvider.allCases.filter { p in identities.contains { $0.provider == p.rawValue } }
    }

    /// An `email` identity means the account has a password.
    static func hasPassword(_ identities: [UserIdentity]) -> Bool {
        identities.contains { $0.provider == "email" }
    }

    /// Supabase refuses to remove the last way in.
    static func canDisconnect(_ identities: [UserIdentity]) -> Bool { identities.count > 1 }

    /// Providers turned on in the auth server's `/auth/v1/settings` answer.
    static func enabled(fromSettings data: Data) -> [SignInProvider] {
        struct Settings: Decodable { let external: [String: Bool]? }
        let external = (try? JSONDecoder().decode(Settings.self, from: data))?.external ?? [:]
        return SignInProvider.allCases.filter { external[$0.rawValue] == true }
    }

    enum Verification: Equatable { case password, provider(SignInProvider) }

    /// How deletion re-verifies the person. Apple comes first when linked: its
    /// fresh authorization code lets the server revoke the Apple tokens, which
    /// App Store guideline 5.1.1(v) asks for.
    static func deletionVerification(_ identities: [UserIdentity]) -> Verification {
        let providers = linked(identities)
        if providers.contains(.apple) { return .provider(.apple) }
        // No identities means they couldn't load: fall back to the password.
        guard let provider = providers.first, !hasPassword(identities) else { return .password }
        return .provider(provider)
    }

    /// Apple's nonce: we send the SHA-256 hash to Apple and the raw value to
    /// Supabase, which checks the token's nonce claim against it.
    static func randomNonce(length: Int = 32) -> String {
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-._")
        var rng = SystemRandomNumberGenerator()
        return String((0..<length).map { _ in charset.randomElement(using: &rng)! })
    }

    static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

struct AppleCredential {
    let idToken: String
    let nonce: String
    /// One-time code the server trades for tokens it can revoke on deletion.
    let authorizationCode: String?
    /// Apple shares the name only the first time someone signs in to the app.
    let fullName: String?
}

@MainActor
enum ProviderAuth {
    static let callback = URL(string: "recbuddy://login-callback")!

    private static var enabledCache: [SignInProvider]?

    /// The providers the backend has turned on. A button for one that's off
    /// opens Supabase's raw "provider is not enabled" page, so the app shows
    /// only these. Empty when the backend can't be reached (asked again next time).
    static func enabledProviders() async -> [SignInProvider] {
        if let enabledCache { return enabledCache }
        var request = URLRequest(url: Supa.url.appending(path: "auth/v1/settings"))
        request.setValue(Supa.anonKey, forHTTPHeaderField: "apikey")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200
        else { return [] }
        let enabled = SignInMethods.enabled(fromSettings: data)
        enabledCache = enabled
        return enabled
    }

    /// Sign in (or create a solo athlete account) with Apple.
    static func signIn(apple cred: AppleCredential) async throws {
        try await Supa.shared.auth.signInWithIdToken(credentials: OpenIDConnectCredentials(
            provider: .apple, idToken: cred.idToken, nonce: cred.nonce))
    }

    /// Sign in (or create a solo athlete account) with Google.
    static func signInWithGoogle() async throws {
        try await Supa.shared.auth.signInWithOAuth(provider: .google, redirectTo: callback)
    }

    /// Connect a provider to the signed-in account.
    static func link(_ provider: SignInProvider) async throws {
        switch provider {
        case .apple:
            let cred = try await appleCredential()
            try await Supa.shared.auth.linkIdentityWithIdToken(credentials: OpenIDConnectCredentials(
                provider: .apple, idToken: cred.idToken, nonce: cred.nonce))
        case .google:
            let response = try await Supa.shared.auth.getLinkIdentityURL(provider: .google, redirectTo: callback)
            let result = try await WebAuth.run(response.url, scheme: callback.scheme!)
            try await Supa.shared.auth.session(from: result)
        }
    }

    /// Sign in again right before deleting the account. Returns Apple's
    /// authorization code for token revocation. `hint` preselects the Google
    /// account; the caller still checks the session is the same person.
    static func reverify(_ provider: SignInProvider, hint: String? = nil) async throws -> String? {
        switch provider {
        case .apple:
            let cred = try await appleCredential()
            try await signIn(apple: cred)
            return cred.authorizationCode
        case .google:
            try await Supa.shared.auth.signInWithOAuth(
                provider: .google, redirectTo: callback,
                queryParams: hint.map { [(name: "login_hint", value: $0)] } ?? [])
            return nil
        }
    }

    static func identities() async throws -> [UserIdentity] {
        try await Supa.shared.auth.userIdentities()
    }

    static func disconnect(_ provider: SignInProvider) async throws {
        guard let identity = try await identities().first(where: { $0.provider == provider.rawValue }) else { return }
        try await Supa.shared.auth.unlinkIdentity(identity)
        _ = try? await Supa.shared.auth.refreshSession()
    }

    /// True when the person closed Apple's sheet or the browser sheet.
    static func isCancel(_ error: Error) -> Bool {
        if let e = error as? ASAuthorizationError, e.code == .canceled { return true }
        if let e = error as? ASWebAuthenticationSessionError, e.code == .canceledLogin { return true }
        return false
    }

    // MARK: – Apple

    static func appleCredential() async throws -> AppleCredential {
        let nonce = SignInMethods.randomNonce()
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        request.nonce = SignInMethods.sha256(nonce)
        let auth = try await AppleSheet().run(request)
        guard let cred = auth.credential as? ASAuthorizationAppleIDCredential,
              let tokenData = cred.identityToken, let idToken = String(data: tokenData, encoding: .utf8)
        else { throw ProviderAuthError.missingToken }
        let name = cred.fullName.map { PersonNameComponentsFormatter().string(from: $0) }?
            .trimmingCharacters(in: .whitespaces)
        return AppleCredential(
            idToken: idToken, nonce: nonce,
            authorizationCode: cred.authorizationCode.flatMap { String(data: $0, encoding: .utf8) },
            fullName: name?.isEmpty == false ? name : nil)
    }
}

enum ProviderAuthError: LocalizedError {
    case missingToken
    var errorDescription: String? { "Apple didn't return a sign-in token. Please try again." }
}

/// Runs one Sign in with Apple request and hands back the result.
@MainActor
private final class AppleSheet: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var continuation: CheckedContinuation<ASAuthorization, Error>?
    private var keepAlive: AppleSheet?

    func run(_ request: ASAuthorizationAppleIDRequest) async throws -> ASAuthorization {
        try await withCheckedThrowingContinuation { cont in
            continuation = cont
            keepAlive = self // the controller holds its delegate weakly
            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            controller.performRequests()
        }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        MainActor.assumeIsolated { finish(.success(authorization)) }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        MainActor.assumeIsolated { finish(.failure(error)) }
    }

    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        MainActor.assumeIsolated { WebAuth.keyWindow() }
    }

    private func finish(_ result: Result<ASAuthorization, Error>) {
        continuation?.resume(with: result)
        continuation = nil
        keepAlive = nil
    }
}

/// The in-app browser sheet for an OAuth URL; returns the callback URL.
@MainActor
enum WebAuth {
    static func run(_ url: URL, scheme: String) async throws -> URL {
        let anchor = Anchor()
        return try await withCheckedThrowingContinuation { cont in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: scheme) { result, error in
                _ = anchor
                if let result { cont.resume(returning: result) }
                else { cont.resume(throwing: error ?? ASWebAuthenticationSessionError(.canceledLogin)) }
            }
            session.presentationContextProvider = anchor
            session.start()
        }
    }

    static func keyWindow() -> UIWindow {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.first.map(UIWindow.init(windowScene:)) ?? UIWindow()
    }

    private final class Anchor: NSObject, ASWebAuthenticationPresentationContextProviding {
        func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
            MainActor.assumeIsolated { WebAuth.keyWindow() }
        }
    }
}
