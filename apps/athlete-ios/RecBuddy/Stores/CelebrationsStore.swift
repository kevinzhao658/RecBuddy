import Foundation
import Observation

/// The celebrations on one completed workout, and sending yours.
@MainActor @Observable final class CelebrationsStore {
    enum Slot: Hashable { case emoji(String, sent: Bool), more }
    /// The server allows this many from one coach on one workout.
    static let maxPerCoach = 5

    private(set) var items: [Celebration] = []
    private(set) var loaded = false
    private(set) var error: String?
    /// Sent from this screen, shown as sent before the server answers.
    private var sentHere: [String] = []

    private let me: String
    private let fetch: () async throws -> [Celebration]
    private let sendEmoji: (String) async throws -> Void

    init(workoutId: String, me: String,
         fetch: (() async throws -> [Celebration])? = nil,
         send: ((String) async throws -> Void)? = nil) {
        self.me = me
        self.fetch = fetch ?? { try await CelebrationsAPI.fetch(workoutId: workoutId) }
        self.sendEmoji = send ?? { try await CelebrationsAPI.send($0, workoutId: workoutId) }
    }

    var mine: [String] {
        let saved = items.filter { $0.coachId == me }.map(\.emoji)
        return saved + sentHere.filter { !saved.contains($0) }
    }
    var isFull: Bool { mine.count >= Self.maxPerCoach }

    /// Your saved emojis, then the … circle, or the emoji you picked with it.
    func slots(saved: [String]) -> [Slot] {
        let mine = mine
        let last: Slot = mine.last { !saved.contains($0) }.map { .emoji($0, sent: true) } ?? .more
        return saved.map { .emoji($0, sent: mine.contains($0)) } + [last]
    }

    func load() async {
        // Badges are extra. If they can't load, the workout still shows.
        if let rows = try? await fetch() { items = rows }
        loaded = true
    }

    /// There is no undo, so each emoji can be sent once.
    func send(_ emoji: String) async {
        guard !mine.contains(emoji), !isFull else { return }
        error = nil
        sentHere.append(emoji)
        do {
            try await sendEmoji(emoji)
            await load()
        } catch {
            sentHere.removeAll { $0 == emoji }
            self.error = "We couldn't send that. Please try again."
        }
    }
}
