import XCTest
import Supabase
@testable import RecBuddy

final class SignInMethodsTests: XCTestCase {
    private func identities(_ providers: [String]) throws -> [UserIdentity] {
        let rows = providers.map { p in
            """
            {"id":"\(p)-sub","identity_id":"\(UUID().uuidString)","user_id":"\(UUID().uuidString)",
             "provider":"\(p)","identity_data":{},"created_at":"2026-11-27T00:00:00Z",
             "last_sign_in_at":"2026-11-27T00:00:00Z","updated_at":"2026-11-27T00:00:00Z"}
            """
        }
        let json = "[\(rows.joined(separator: ","))]"
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([UserIdentity].self, from: Data(json.utf8))
    }

    func testLinkedProvidersAndPassword() throws {
        let ids = try identities(["email", "google"])
        XCTAssertEqual(SignInMethods.linked(ids), [.google])
        XCTAssertTrue(SignInMethods.hasPassword(ids))
        XCTAssertTrue(SignInMethods.canDisconnect(ids))
        XCTAssertFalse(SignInMethods.canDisconnect(try identities(["apple"])))
    }

    func testDeletionPrefersAppleSoItsTokensGetRevoked() throws {
        XCTAssertEqual(SignInMethods.deletionVerification(try identities(["email", "apple"])), .provider(.apple))
    }

    func testDeletionUsesThePasswordWhenThereIsOne() throws {
        XCTAssertEqual(SignInMethods.deletionVerification(try identities(["email", "google"])), .password)
        // Identities failed to load: fall back to the password, as before.
        XCTAssertEqual(SignInMethods.deletionVerification([]), .password)
    }

    func testDeletionWithoutAPasswordSignsInAgain() throws {
        XCTAssertEqual(SignInMethods.deletionVerification(try identities(["google"])), .provider(.google))
    }

    func testShowsOnlyProvidersTheBackendHasOn() {
        let settings = Data(#"{"external":{"apple":true,"google":false,"email":true,"github":true}}"#.utf8)
        XCTAssertEqual(SignInMethods.enabled(fromSettings: settings), [.apple])
        XCTAssertEqual(SignInMethods.enabled(fromSettings: Data("not json".utf8)), [])
    }

    func testAppleNonceIsRandomAndHashed() {
        let a = SignInMethods.randomNonce(), b = SignInMethods.randomNonce()
        XCTAssertEqual(a.count, 32)
        XCTAssertNotEqual(a, b)
        XCTAssertEqual(SignInMethods.sha256("abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }
}
