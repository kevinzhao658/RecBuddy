import Foundation

/// A dot on the weekly bar: the miles planned by the end of a day with a run.
/// The week's last run has none, because the end of the bar already marks it.
struct MileMark: Equatable, Identifiable {
    let date: String
    let miles: Double
    /// Where the plan expects you to be by the end of today, rest days included.
    var isToday = false
    var id: String { date }

    static func week(_ dates: [String], planned: [String: Double], today: String) -> [MileMark] {
        var total = 0.0, marks: [MileMark] = []
        for date in dates {
            guard let miles = planned[date], miles > 0 else { continue }
            total += miles
            marks.append(MileMark(date: date, miles: total))
        }
        if dates.contains(today), let i = marks.lastIndex(where: { $0.date <= today }) { marks[i].isToday = true }
        return Array(marks.dropLast())
    }
}
