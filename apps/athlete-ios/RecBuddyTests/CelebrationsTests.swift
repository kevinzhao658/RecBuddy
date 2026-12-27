import Testing
import Foundation
@testable import RecBuddy

private struct Offline: Error {}
private func sent(_ emoji: String, _ coach: String, _ at: Int = 0) -> Celebration {
    Celebration(emoji: emoji, coachId: coach.lowercased(), coachName: coach, createdAt: "2026-12-24T10:00:\(String(format: "%02d", at))Z")
}

struct BadgeStackTests {
    @Test func mostSentFirstAndTiesByEarliest() {
        let stack = BadgeStack([sent("🔥", "Dani", 1), sent("🎉", "Dani", 2), sent("👏", "Lena", 3), sent("🎉", "Marcus", 4)])
        #expect(stack.shown.map(\.emoji) == ["🎉", "🔥", "👏"])
        #expect(stack.shown.map(\.count) == [2, 1, 1])
        #expect(stack.hiddenCount == 0)
    }

    @Test func fourShowAndTheRestAreCounted() {
        let stack = BadgeStack(["🎉", "🔥", "👏", "💪", "🚀", "❤️"].enumerated().map { sent($1, "Dani", $0) })
        #expect(stack.shown.map(\.emoji) == ["🎉", "🔥", "👏", "💪"])
        #expect(stack.hiddenCount == 2)
        #expect(stack.all.count == 6)
    }

    @Test func eachCoachIsNamedOnce() {
        let items = [sent("🎉", "Dani"), sent("🔥", "Dani"), sent("🎉", "Marcus"), sent("🎉", "Lena")]
        #expect(Celebration.names(items) == "Dani, Marcus, and Lena")
        #expect(Celebration.names([sent("🎉", "Dani"), sent("🎉", "Marcus")]) == "Dani and Marcus")
    }
}

@MainActor struct CelebrationsStoreTests {
    private func store(_ items: [Celebration] = [], send: @escaping (String) async throws -> Void = { _ in }) async -> CelebrationsStore {
        let s = CelebrationsStore(workoutId: "w", me: "dani", fetch: { items }, send: send)
        await s.load()
        return s
    }

    @Test func aSentEmojiCantBeSentAgain() async {
        var sends: [String] = []
        let s = await store { sends.append($0) }
        #expect(s.slots(saved: ["🎉", "🔥"]) == [.emoji("🎉", sent: false), .emoji("🔥", sent: false), .more])
        await s.send("🎉")
        await s.send("🎉")
        #expect(sends == ["🎉"])
        #expect(s.slots(saved: ["🎉", "🔥"]) == [.emoji("🎉", sent: true), .emoji("🔥", sent: false), .more])
    }

    @Test func aFailedSendEnablesItAgain() async {
        let s = await store { _ in throw Offline() }
        await s.send("🎉")
        #expect(s.slots(saved: ["🎉"]) == [.emoji("🎉", sent: false), .more])
        #expect(s.error == "We couldn't send that. Please try again.")
    }

    @Test func picksJoinTheRowBeforeTheMoreCircle() async {
        let s = await store()
        await s.send("🚀")
        await s.send("🦄")
        #expect(s.slots(saved: ["🎉"]) == [.emoji("🎉", sent: false), .emoji("🚀", sent: true), .emoji("🦄", sent: true), .more])
    }

    @Test func pickingASavedEmojiUsesItsOwnCircle() async {
        let s = await store()
        await s.send("🎉")
        #expect(s.slots(saved: ["🎉"]) == [.emoji("🎉", sent: true), .more])
    }

    @Test func otherCoachesDontUseUpYours() async {
        let s = await store([sent("🎉", "Marcus")])
        #expect(s.slots(saved: ["🎉"]) == [.emoji("🎉", sent: false), .more])
    }

    @Test func fiveIsTheMost() async {
        // Sent before the coach changed their saved emojis.
        let s = await store(["1️⃣", "2️⃣", "3️⃣", "4️⃣", "5️⃣"].map { sent($0, "Dani") })
        #expect(s.isFull)
    }
}

@MainActor struct CelebrationRainTests {
    private func unseen(_ id: String, _ emoji: String = "🎉") -> UnseenCelebration { .init(id: id, workoutId: "w", emoji: emoji) }

    @Test func unseenEmojisPlayOnceTogetherAndAreMarkedSeen() async {
        var marked: [[String]] = []
        let rain = CelebrationRain(fetch: { [self.unseen("a"), self.unseen("b", "🔥")] }, markSeen: { marked.append($0) })
        await rain.check(reduceMotion: false)
        #expect(rain.showers.map(\.emojis) == [["🎉", "🔥"]])
        #expect(marked == [["a", "b"]])
    }

    @Test func anEventThatArrivesTwiceRainsOnce() async {
        let rain = CelebrationRain(fetch: { [self.unseen("a")] }, markSeen: { _ in throw Offline() })
        await rain.check(reduceMotion: false)
        await rain.check(reduceMotion: false)
        #expect(rain.showers.count == 1)
    }

    @Test func reduceMotionMarksThemSeenWithoutRain() async {
        var marked: [String] = []
        let rain = CelebrationRain(fetch: { [self.unseen("a")] }, markSeen: { marked += $0 })
        await rain.check(reduceMotion: true)
        #expect(rain.showers.isEmpty)
        #expect(marked == ["a"])
    }

    @Test func neverMoreThanSixtyDrops() {
        #expect(EmojiRain.drops(for: ["🎉"]).count <= 60)
        let many = EmojiRain.drops(for: (0..<200).map { "\($0)" })
        #expect(many.count == 60)
        #expect(many.allSatisfy { $0.delay + $0.duration <= EmojiRain.length })
    }
}

struct WorkoutQuoteTests {
    @Test func aWorkoutOnlyAttachesToItsAthletesTeamChat() {
        let quote = WorkoutQuote(workoutId: "w", date: "2026-12-24", type: "easy", title: "Easy Run", athleteId: "maya")
        #expect(quote.belongs(inTeamChatOf: "maya"))
        #expect(!quote.belongs(inTeamChatOf: "jonah"))
        #expect(!quote.belongs(inTeamChatOf: nil))
    }
}
