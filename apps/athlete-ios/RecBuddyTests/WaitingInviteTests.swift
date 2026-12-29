import Foundation
import Testing
@testable import RecBuddy

@Suite struct WaitingInviteTests {
    private let now = Date(timeIntervalSince1970: 1_798_502_400)   // 2026-12-29 00:00 UTC
    private var utc: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = .gmt; return c }
    private func invite(_ expiresAt: String, name: String? = "Bob Winkle") -> WaitingInvite {
        WaitingInvite(id: "i1", code: "ABCD2345", athleteName: name, expiresAt: expiresAt)
    }

    @Test func decodesTheServerRow() throws {
        let json = #"[{"id":"i1","code":"ABCD2345","athlete_name":null,"expires_at":"2027-01-12T15:48:35.351353+00:00"}]"#
        let row = try #require(try JSONDecoder().decode([WaitingInvite].self, from: Data(json.utf8)).first)
        #expect(row.code == "ABCD2345")
        #expect(row.name == "Unnamed athlete")
    }

    @Test func saysWhenTheCodeExpires() {
        #expect(invite("2026-12-29T09:00:00.351353+00:00").expiry(now: now, calendar: utc) == "Expires today")
        #expect(invite("2026-12-30T00:10:00+00:00").expiry(now: now, calendar: utc) == "Expires tomorrow")
        #expect(invite("2027-01-12T08:00:00.1+00:00").expiry(now: now, calendar: utc) == "Expires in 14 days")
        #expect(invite("2026-12-28T23:50:00+00:00").expiry(now: now, calendar: utc) == "Expired")
        #expect(invite("not a date").expiry(now: now, calendar: utc) == nil)
    }

    @Test func aBlankNameStillReads() {
        #expect(invite("2026-12-28T00:00:00+00:00", name: "  ").name == "Unnamed athlete")
        #expect(invite("2026-12-28T00:00:00+00:00").name == "Bob Winkle")
    }

    @Test func theSharedMessageCarriesTheCode() {
        #expect(WaitingInvite.message(code: "ABCD2345") == "Join me on RecBuddy. Your invite code is ABCD2345.")
    }
}
