import Foundation
import Observation
import Supabase

/// Emojis your coaches sent that you haven't seen yet. Everything unseen falls
/// together, once, when the app opens or as soon as it arrives.
@MainActor @Observable final class CelebrationRain {
    struct Shower: Identifiable, Equatable {
        let id = UUID()
        let emojis: [String]
    }

    private(set) var showers: [Shower] = []
    /// Goes up when new ones arrive, so an open workout can refresh its badges.
    private(set) var arrivals = 0
    private var handled: Set<String> = []

    private let fetch: () async throws -> [UnseenCelebration]
    private let markSeen: ([String]) async throws -> Void

    init(fetch: @escaping () async throws -> [UnseenCelebration] = CelebrationsAPI.unseen,
         markSeen: @escaping ([String]) async throws -> Void = CelebrationsAPI.markSeen) {
        self.fetch = fetch
        self.markSeen = markSeen
    }

    func check(reduceMotion: Bool) async {
        guard let unseen = try? await fetch(), !unseen.isEmpty else { return }
        // Two checks can overlap, or marking seen can fail. Neither rains twice.
        let new = unseen.filter { handled.insert($0.id).inserted }
        if !new.isEmpty {
            arrivals += 1
            if !reduceMotion { showers.append(Shower(emojis: new.map(\.emoji))) }
        }
        try? await markSeen(unseen.map(\.id))
    }

    func finish(_ shower: Shower) { showers.removeAll { $0.id == shower.id } }

    /// Calls back for every celebration that arrives, until cancelled.
    func listen(athleteId: String, onArrival: () async -> Void) async {
        let channel = Supa.shared.channel("celebrations:\(athleteId)")
        let inserts = channel.postgresChange(InsertAction.self, schema: "public", table: "workout_celebrations",
                                             filter: .eq("athlete_id", value: athleteId))
        try? await channel.subscribeWithError()
        for await _ in inserts { await onArrival() }
        await Supa.shared.removeChannel(channel)
    }
}
