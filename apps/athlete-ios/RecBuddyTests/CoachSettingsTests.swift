import Testing
import Foundation
import Supabase
@testable import RecBuddy

@MainActor struct CoachSettingsTests {
    private func decode(_ json: String) throws -> [CoachSettings] {
        try JSONDecoder().decode([CoachSettings].self, from: Data(json.utf8))
    }

    @Test func noRowMeansTheDefaults() async {
        let store = CoachSettingsStore(coachId: "c", fetch: { nil }, save: { _ in })
        await store.load()
        #expect(store.loaded)
        #expect(store.settings == CoachSettings(athletesCanEdit: false, celebrationEmojis: ["🎉"], raceWindowWeeks: 2))
    }

    @Test func aNullWindowMeansNeverNotTheDefault() throws {
        let row = try decode(#"[{"athletes_can_edit":true,"celebration_emojis":["🔥"],"race_window_weeks":null}]"#)[0]
        #expect(row.raceWindowWeeks == nil)
        #expect(row.athletesCanEdit)
        #expect(row.row(coachId: "c")["race_window_weeks"] == .null) // sent, not left out
        #expect(row.windowLabel == "Never")
    }

    @Test func oneToFourDifferentEmojis() {
        var s = CoachSettings.defaults
        s.removeEmoji("🎉"); #expect(s.celebrationEmojis == ["🎉"]) // the last one stays
        for e in ["🔥", "🔥", "👏", "💪", "🚀"] { s.addEmoji(e) }
        #expect(s.celebrationEmojis == ["🎉", "🔥", "👏", "💪"])
        s.addEmoji("a"); s.removeEmoji("🎉")
        #expect(s.celebrationEmojis == ["🔥", "👏", "💪"])
    }

    @Test func onlySingleEmojisCount() {
        for e in ["🎉", "❤️", "👨‍👩‍👧", "👍🏽", "🇺🇸", "1️⃣", "☀️"] { #expect(EmojiText.isEmoji(e), "\(e)") }
        for e in ["", "a", "1", "#", "🎉🎉", "hi 🎉", " "] { #expect(!EmojiText.isEmoji(e), "\(e)") }
    }

    @Test func aFailedSavePutsTheOldValueBack() async {
        struct Offline: Error {}
        let store = CoachSettingsStore(coachId: "c", fetch: { nil }, save: { _ in throw Offline() })
        await store.load()
        await store.update { $0.athletesCanEdit = true }
        #expect(!store.settings.athletesCanEdit)
        #expect(store.error == "We couldn't save that. Please try again.")
    }

    @Test func nothingIsSavedBeforeTheRealValuesArrive() async {
        struct Offline: Error {}
        var saves = 0
        let store = CoachSettingsStore(coachId: "c", fetch: { throw Offline() }, save: { _ in saves += 1 })
        await store.load()
        await store.update { $0.athletesCanEdit = true }
        #expect(!store.loaded)
        #expect(saves == 0)
    }

    @Test func settingsListsEverythingInOrder() {
        let athlete = SettingsPage.groups(isCoach: false)
        #expect(athlete.map(\.title) == [nil, "Personalization", nil])
        #expect(athlete.map(\.pages) == [[.profile, .raceGoal, .coaches], [.background, .accessibility, .preferences, .notifications],
                                         [.appsAndDevices, .privacy, .account, .helpAndLegal]])
        #expect(SettingsPage.groups(isCoach: true)[2].pages == [.appsAndDevices, .privacy, .account, .coachSettings, .helpAndLegal])
    }
}
