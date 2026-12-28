import Foundation

/// One emoji a coach sent for a completed workout.
struct Celebration: Decodable, Equatable {
    let emoji: String
    let coachId: String
    let coachName: String
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case emoji
        case coachId = "coach_id"
        case coachName = "coach_name"
        case createdAt = "created_at"
    }

    /// "Dani, Marcus, and Lena", each coach once, in the order they first sent one.
    static func names(_ items: [Celebration]) -> String {
        var seen: Set<String> = []
        let names = items.filter { seen.insert($0.coachId).inserted }.map(\.coachName)
        let list = ListFormatter()
        list.locale = Locale(identifier: "en_US")
        return list.string(from: names) ?? names.joined(separator: ", ")
    }
}

/// An emoji the athlete hasn't seen fall yet.
struct UnseenCelebration: Decodable, Equatable {
    let id: String
    let workoutId: String
    let emoji: String

    enum CodingKeys: String, CodingKey {
        case id, emoji
        case workoutId = "workout_id"
    }
}

/// Matching emojis grouped into badges: most sent first, ties by earliest.
struct BadgeStack: Equatable {
    struct Badge: Equatable, Identifiable {
        let emoji: String
        var count: Int
        var id: String { emoji }
    }
    static let maxShown = 4

    let all: [Badge]
    var shown: [Badge] { Array(all.prefix(Self.maxShown)) }
    var hiddenCount: Int { all.dropFirst(Self.maxShown).reduce(0) { $0 + $1.count } }

    /// `items` come from the server oldest first.
    init(_ items: [Celebration]) {
        var badges: [Badge] = []
        for item in items {
            if let i = badges.firstIndex(where: { $0.emoji == item.emoji }) { badges[i].count += 1 }
            else { badges.append(Badge(emoji: item.emoji, count: 1)) }
        }
        all = badges.enumerated()
            .sorted { ($1.element.count, $0.offset) < ($0.element.count, $1.offset) }
            .map(\.element)
    }
}

enum CelebrationsAPI {
    static func fetch(workoutId: String) async throws -> [Celebration] {
        try await Supa.shared.rpc("workout_celebrations_for", params: ["p_workout_id": workoutId]).execute().value
    }

    static func send(_ emoji: String, workoutId: String) async throws {
        try await Supa.shared.rpc("celebrate_workout", params: ["p_workout_id": workoutId, "p_emoji": emoji]).execute()
    }

    static func unseen() async throws -> [UnseenCelebration] {
        try await Supa.shared.rpc("my_unseen_celebrations").execute().value
    }

    static func markSeen(_ ids: [String]) async throws {
        try await Supa.shared.rpc("mark_celebrations_seen", params: ["p_ids": ids]).execute()
    }
}
