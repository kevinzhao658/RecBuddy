import Testing
import Foundation
@testable import RecBuddy

@MainActor struct AthletesStoreTests {
    private let today = "2026-12-24"
    private func row(_ name: String, race: String? = nil, date: String? = nil, unread: Bool = false) -> AthleteRow {
        AthleteRow(athleteId: name, name: name, initials: "XX", avatarUrl: nil, relationship: "head",
                   permission: "admin", goalRace: race, goalDate: date, startDate: nil,
                   planWeek: nil, planWeeks: nil, unread: unread)
    }

    @Test func soonestRaceFirstThenEveryoneElseByName() {
        let rows = [row("Zoe"), row("Theo", race: "Marathon", date: "2027-04-19"),
                    row("Past Pat", race: "10K", date: "2026-12-01"), row("alex"),
                    row("Elise", race: "5K", date: "2027-01-03"), row("Today Tim", race: "5K", date: "2026-12-24"),
                    row("Ana", race: "5K", date: "2027-01-03")]
        #expect(AthletesStore.sorted(rows, today: today).map(\.name)
                == ["Today Tim", "Ana", "Elise", "Theo", "alex", "Past Pat", "Zoe"])
    }

    @Test func searchIgnoresCaseAndAccents() async {
        let rows = [row("José Núñez"), row("Maya Chen")]
        let store = AthletesStore(fetch: { rows })
        await store.load()
        #expect(store.filtered("nunez").map(\.name) == ["José Núñez"])
        #expect(store.filtered(" MAYA ").map(\.name) == ["Maya Chen"])
        #expect(store.filtered("  ").count == 2)
        #expect(store.filtered("zzz").isEmpty)
    }

    @Test func aFailedReloadKeepsTheListAndSaysSo() async {
        struct Offline: Error {}
        nonisolated(unsafe) var fail = false
        let rows = [row("Maya Chen")]
        let store = AthletesStore(fetch: { if fail { throw Offline() }; return rows })
        await store.load()
        #expect(store.error == nil)
        fail = true
        await store.load()
        #expect(store.athletes.map(\.name) == ["Maya Chen"])
        #expect(store.error != nil)
        fail = false
        await store.load()
        #expect(store.error == nil)
    }

    @Test func aFirstLoadThatFailsIsNotAnEmptyRoster() async {
        struct Offline: Error {}
        let store = AthletesStore(fetch: { throw Offline() })
        await store.load()
        #expect(!store.loaded)
        #expect(store.error != nil)
    }

    @Test func rowsSpeakTheUnreadMessageAndRace() {
        #expect(row("Maya Chen", unread: true).spokenText(today: today) == "Maya Chen, unread message, No race set")
        #expect(row("Maya Chen", race: "Marathon", date: "2027-01-03").spokenText(today: today)
                == "Maya Chen, Marathon, Jan 3, 10 days until Marathon")
    }

    @Test func theRaceLine() {
        #expect(row("A", race: "10K", date: "2027-02-07").raceLine == "10K, Feb 7")
        #expect(row("A", race: "10K").raceLine == "10K")
        #expect(row("A", date: "2027-02-07").raceLine == "Race, Feb 7")
        #expect(row("A").raceLine == "No race set")
    }
}
