import Foundation

/// The calendar card's rules: one week when folded, the whole month when open.
enum CalendarFold {
    private static let threshold: CGFloat = 40

    static func heading(open: Bool, monday: String, month: String) -> String {
        if open { return Week.fmtMonthYear(month) }
        let sunday = Week.addDays(monday, 6)
        let sameMonth = Week.firstOfMonth(monday) == Week.firstOfMonth(sunday)
        let end = sameMonth ? String(Int(sunday.suffix(2)) ?? 0) : Week.fmtShortDate(sunday)
        return "\(Week.fmtShortDate(monday)) – \(end)"
    }

    /// Pulling down opens the month, pushing up folds it.
    static func isOpen(afterDragging vertical: CGFloat, sideways: CGFloat, from open: Bool) -> Bool {
        guard abs(vertical) > threshold, abs(vertical) > abs(sideways) else { return open }
        return vertical > 0
    }

    /// +1 for the next week or month, -1 for the one before.
    static func step(sideways: CGFloat, vertical: CGFloat) -> Int? {
        guard abs(sideways) > threshold, abs(sideways) > abs(vertical) else { return nil }
        return sideways < 0 ? 1 : -1
    }

    /// The month's days in rows of seven, Monday first.
    static func rows(month: String) -> [[String]] {
        let days = Week.monthGridDates(anchor: month)
        return stride(from: 0, to: days.count, by: 7).map { Array(days[$0..<min($0 + 7, days.count)]) }
    }
}
