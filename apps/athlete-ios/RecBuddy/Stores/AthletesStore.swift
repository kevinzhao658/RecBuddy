import Foundation
import Observation
import Supabase

/// One athlete in a coach's list, from the `my_athletes` function.
struct AthleteRow: Decodable, Identifiable, Equatable {
    let athleteId: String
    let name: String
    let initials: String
    let avatarUrl: String?
    let relationship: String
    let permission: String
    let goalRace: String?
    let goalDate: String?
    let startDate: String?
    let planWeek: Int?
    let planWeeks: Int?
    /// They wrote something this coach hasn't read.
    let unread: Bool

    var id: String { athleteId }
    enum CodingKeys: String, CodingKey {
        case name, initials, relationship, permission, unread
        case athleteId = "athlete_id"
        case avatarUrl = "avatar_url"
        case goalRace = "goal_race"
        case goalDate = "goal_date"
        case startDate = "start_date"
        case planWeek = "plan_week"
        case planWeeks = "plan_weeks"
    }

    var person: CalendarPerson {
        CalendarPerson(id: athleteId, name: name, initials: initials, avatarUrl: avatarUrl,
                       access: .coach(permission: permission))
    }

    var raceLine: String { Self.raceLine(race: goalRace, date: goalDate) }
    static func raceLine(race: String?, date: String?) -> String {
        guard race != nil || date != nil else { return "No race set" }
        return [race ?? "Race", date.map { Week.fmtShortDate($0) }].compactMap { $0 }.joined(separator: ", ")
    }

    func countdown(windowWeeks: Int?, today: String) -> RaceCountdown? {
        RaceCountdown(raceName: goalRace, raceDate: goalDate, startDate: startDate,
                      planWeek: planWeek, planWeeks: planWeeks, windowWeeks: windowWeeks, today: today)
    }

    func spokenText(today: String) -> String {
        [name, unread ? "unread message" : nil, raceLine,
         countdown(windowWeeks: nil, today: today)?.spokenText].compactMap { $0 }.joined(separator: ", ")
    }
}

/// The athletes this coach is linked to.
@Observable @MainActor
final class AthletesStore {
    private(set) var athletes: [AthleteRow] = []
    /// True once a load has worked, so an empty list really means no athletes.
    private(set) var loaded = false
    private(set) var error: String?
    private let fetch: () async throws -> [AthleteRow]

    init(fetch: @escaping () async throws -> [AthleteRow] = {
        try await Supa.shared.rpc("my_athletes").execute().value
    }) {
        self.fetch = fetch
    }

    func load() async {
        do {
            athletes = Self.sorted(try await fetch(), today: Week.todayISO())
            loaded = true
            error = nil
        } catch is CancellationError {
            // The screen went away mid-request; nothing to report.
        } catch {
            self.error = "Couldn't load your athletes. Pull to retry."
        }
    }

    func filtered(_ query: String) -> [AthleteRow] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? athletes : athletes.filter { $0.name.localizedStandardContains(q) }
    }

    /// Soonest race first. No race, or one that has passed, goes last by name.
    static func sorted(_ rows: [AthleteRow], today: String) -> [AthleteRow] {
        rows.sorted { a, b in
            let x = a.goalDate.flatMap { $0 >= today ? $0 : nil }
            let y = b.goalDate.flatMap { $0 >= today ? $0 : nil }
            if x != y { return (x ?? "9999") < (y ?? "9999") }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }
}
