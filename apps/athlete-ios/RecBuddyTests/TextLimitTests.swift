import Testing
@testable import RecBuddy

struct TextLimitTests {
    @Test func shortTextIsUntouched() {
        #expect(TextLimit.clip("Tempo Run", to: 30) == "Tempo Run")
        #expect(TextLimit.clip(String(repeating: "x", count: 30), to: 30).count == 30)
    }
    @Test func longTextStopsAtTheLimit() {
        #expect(TextLimit.clip(String(repeating: "x", count: 31), to: 30).count == 30)
    }
    @Test func anEmojiIsKeptWholeOrLeftOut() {
        // Four characters to the database, one to the person typing.
        #expect(TextLimit.clip("Run 👩🏽‍🚀", to: 7) == "Run ")
        #expect(TextLimit.clip("Run 👩🏽‍🚀", to: 8) == "Run 👩🏽‍🚀")
    }
    @Test func everyDefaultTitleFits() {
        for type in ["easy", "long", "speed", "tempo", "recovery", "cross", "rest", "other"] {
            #expect(WorkoutDraft.defaultTitle(type).count <= TextLimit.workoutTitle)
        }
    }
}
