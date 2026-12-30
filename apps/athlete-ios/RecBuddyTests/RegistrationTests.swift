import Foundation
import Supabase
import Testing
@testable import RecBuddy

@Suite struct RegistrationTests {
    private let now = Date(timeIntervalSince1970: 1_798_000_000)

    private func profile(_ more: String = "") throws -> Profile {
        try JSONDecoder().decode(Profile.self, from: Data("""
        {"id":"a1","role":"athlete","name":"Ana","email":"ana@x.com","initials":"A"\(more)}
        """.utf8))
    }

    private func pending(_ p: Profile, age: TimeInterval, _ metadata: [String: AnyJSON] = [:]) -> Bool {
        Registration.isPending(p, createdAt: now.addingTimeInterval(-age), metadata: metadata, now: now)
    }

    @Test func aBrandNewAccountWithNoAnswersRegisters() throws {
        #expect(pending(try profile(), age: 60))
    }

    @Test func existingAccountsGoStraightIn() throws {
        #expect(!pending(try profile(), age: 86_400))
    }

    @Test func anyoneWhoAnsweredGoesStraightIn() throws {
        #expect(!pending(try profile(#","experience_level":"new","primary_goal":"fit""#), age: 60))
        #expect(!pending(try profile(#","is_coach":true"#), age: 60))
        #expect(!pending(try profile(), age: 60, ["coaching": ["specialties": ["running"]]]))
    }

    @Test func leavingPartwayAsksAgainLater() throws {
        #expect(pending(try profile(), age: 86_400, ["registering": true]))
        #expect(!pending(try profile(#","is_coach":true"#), age: 86_400, ["registering": true]))
    }

    /// Without a name from Apple or Google, the server uses the start of the email.
    @Test func aNameMadeFromTheEmailIsNotSuggested() throws {
        #expect(Registration.suggestedName(try profile()) == "Ana")
        #expect(Registration.suggestedName(try profile(#","x":1"#).named("ana")) == "")
    }
}

private extension Profile {
    func named(_ name: String) -> Profile { var p = self; p.name = name; return p }
}
