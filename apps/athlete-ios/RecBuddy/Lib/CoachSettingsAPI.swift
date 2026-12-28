import Foundation
import Supabase

/// What a coach chose in Coach settings. Saved on their account.
struct CoachSettings: Codable, Equatable {
    static let maxEmojis = 4
    static let defaults = CoachSettings(athletesCanEdit: false, celebrationEmojis: ["🎉"], raceWindowWeeks: 2)

    var athletesCanEdit: Bool
    var celebrationEmojis: [String]
    /// Weeks before a race when the countdown turns green; nil means never.
    var raceWindowWeeks: Int?

    enum CodingKeys: String, CodingKey {
        case athletesCanEdit = "athletes_can_edit"
        case celebrationEmojis = "celebration_emojis"
        case raceWindowWeeks = "race_window_weeks"
    }

    var windowLabel: String { Self.windowLabel(raceWindowWeeks) }
    static func windowLabel(_ weeks: Int?) -> String {
        weeks.map { $0 == 1 ? "1 week" : "\($0) weeks" } ?? "Never"
    }

    mutating func addEmoji(_ emoji: String) {
        guard EmojiText.isEmoji(emoji), celebrationEmojis.count < Self.maxEmojis,
              !celebrationEmojis.contains(emoji) else { return }
        celebrationEmojis.append(emoji)
    }

    /// At least one stays.
    mutating func removeEmoji(_ emoji: String) {
        guard celebrationEmojis.count > 1 else { return }
        celebrationEmojis.removeAll { $0 == emoji }
    }

    /// Never is sent as null. Leaving it out would save the default instead.
    func row(coachId: String) -> [String: AnyJSON] {
        ["coach_id": .string(coachId),
         "athletes_can_edit": .bool(athletesCanEdit),
         "celebration_emojis": .array(celebrationEmojis.map(AnyJSON.string)),
         "race_window_weeks": raceWindowWeeks.map(AnyJSON.integer) ?? .null]
    }
}

enum CoachSettingsAPI {
    /// nil when the coach has never changed a setting.
    static func fetch(coachId: String) async throws -> CoachSettings? {
        let rows: [CoachSettings] = try await Supa.shared.from("coach_settings").select()
            .eq("coach_id", value: coachId).execute().value
        return rows.first
    }

    static func save(_ settings: CoachSettings, coachId: String) async throws {
        try await Supa.shared.from("coach_settings").upsert(settings.row(coachId: coachId)).execute()
    }
}
