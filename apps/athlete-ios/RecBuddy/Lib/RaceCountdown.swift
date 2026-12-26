import Foundation

/// Days left until a race.
/// Nil when there's no race, its date can't be read, or it has passed.
struct RaceCountdown: Equatable {
    let days: Int
    /// Inside the coach's "turn green" window.
    let isClose: Bool
    /// "85 days", or "Race day".
    let shortText: String
    let spokenText: String

    init?(raceName: String?, raceDate: String?, windowWeeks: Int?, today: String) {
        guard let raceDate, let left = Week.daysBetween(today, raceDate), left >= 0 else { return nil }
        days = left
        isClose = windowWeeks.map { left <= $0 * 7 } ?? false

        let count = "\(left) \(left == 1 ? "day" : "days")"
        shortText = left == 0 ? "Race day" : count

        let name = raceName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if left == 0 {
            spokenText = name.isEmpty ? "Race day" : "Race day: \(name)"
        } else {
            spokenText = "\(count) until \(name.isEmpty ? "race day" : name)"
        }
    }
}
