import Foundation

/// Days left until a race, and how much of the training block is done.
/// Nil when there's no race, its date can't be read, or it has passed.
struct RaceCountdown: Equatable {
    let days: Int
    /// 0 at the start of training, 1 on race day.
    let progress: Double
    /// Inside the coach's "turn green" window.
    let isClose: Bool
    let spokenText: String

    init?(raceName: String?, raceDate: String?, startDate: String?,
          planWeek: Int?, planWeeks: Int?, windowWeeks: Int?, today: String) {
        guard let raceDate, let left = Week.daysBetween(today, raceDate), left >= 0 else { return nil }
        days = left
        isClose = windowWeeks.map { left <= $0 * 7 } ?? false

        if left == 0 {
            progress = 1
        } else if let startDate, let total = Week.daysBetween(startDate, raceDate) {
            progress = total > 0 ? min(1, max(0, 1 - Double(left) / Double(total))) : 0
        } else if let planWeek, let planWeeks, planWeeks > 0 {
            progress = min(1, max(0, Double(planWeek) / Double(planWeeks)))
        } else {
            progress = 0
        }

        let name = raceName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if left == 0 {
            spokenText = name.isEmpty ? "Race day" : "Race day: \(name)"
        } else {
            spokenText = "\(left) \(left == 1 ? "day" : "days") until \(name.isEmpty ? "race day" : name)"
        }
    }
}
