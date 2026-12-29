import Foundation
import Testing
@testable import RecBuddy

@MainActor @Suite struct CoachProfileTests {
    @Test func blankAnswersAreSavedAsNothing() {
        let p = CoachProfile(specialties: [.strength, .running], organization: "  ", website: "harbortri.com ", bio: " Ironman coach\n", listed: false)
        #expect(p.problem == nil)
        #expect(p.saved == .init(specialties: ["running", "strength"], organization: nil, website: "https://harbortri.com", bio: "Ironman coach", listed: false))
    }

    @Test func needsASpecialtyAndARealWebsite() {
        #expect(CoachProfile().problem == "Pick what you coach.")
        for bad in ["harbor", "not a site.com", "javascript:alert(1)", "me@club.com", "a.co/" + String(repeating: "x", count: 200)] {
            #expect(CoachProfile(specialties: [.running], website: bad).problem?.contains("website") == true, "\(bad)")
        }
        #expect(WebAddress("HTTP://club.org/team") == .ok("HTTP://club.org/team"))
        #expect(WebAddress(" ") == .blank)
    }

    @Test func specialtiesReadInOneOrderAndSkipNewOnes() {
        #expect(Specialty.text(["strength", "running", "yoga"]) == "Running, Strength")
        #expect(Specialty.text(nil) == "")
    }

    @Test func searchNeedsTwoLettersAndKeepsResultsWhenItFails() async throws {
        let hit = try JSONDecoder().decode(CoachHit.self, from: Data(#"{"id":"c1","name":"Dani","initials":"D","avatar_url":null,"organization":"Harbor Tri Club","bio":null,"website":null,"specialties":["running"],"request_id":null,"connected":false}"#.utf8))
        #expect(hit.line == "Harbor Tri Club, Running")
        var asked: [String] = [], fails = false
        let store = CoachSearch { asked.append($0); if fails { throw URLError(.notConnectedToInternet) }; return [hit] }
        await store.search("D")
        #expect(asked.isEmpty && store.searched.isEmpty)
        await store.search("Da")
        #expect(store.hits == [hit] && store.searched == "Da")
        fails = true
        await store.search("Dan")
        #expect(store.error != nil && store.hits == [hit])
    }

    @Test func theHumanCheckIsOnTheWebsite() {
        #expect(HumanCheck.page.path() == "/human-check")
        #expect(HumanCheck.page.host() != nil)
    }
}
