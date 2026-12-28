import CoreGraphics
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

    /// Where a drag comes to rest: a flick decides, otherwise a quarter of the way is enough.
    static func settlesOpen(progress: CGFloat, flick: CGFloat, from open: Bool) -> Bool {
        if abs(flick) > 80 { return flick > 0 }
        return open ? progress > 0.75 : progress > 0.25
    }

    /// +1 for the next week or month, -1 for the one before.
    static func step(sideways: CGFloat, vertical: CGFloat) -> Int? {
        guard abs(sideways) > threshold, abs(sideways) > abs(vertical) else { return nil }
        return sideways < 0 ? 1 : -1
    }

    /// The week a sideways pull lands on: a flick decides, otherwise it takes a third of the way.
    static func page(pulled: CGFloat, flick: CGFloat, width: CGFloat) -> Int {
        guard width > 0 else { return 0 }
        if abs(flick) > 60 { return flick * pulled < 0 ? 0 : flick < 0 ? 1 : -1 }   // flicking back stays
        guard abs(pulled) > width / 3 else { return 0 }
        return pulled < 0 ? 1 : -1
    }

    /// The month's days in rows of seven, Monday first.
    static func rows(month: String) -> [[String]] {
        let days = Week.monthGridDates(anchor: month)
        return stride(from: 0, to: days.count, by: 7).map { Array(days[$0..<min($0 + 7, days.count)]) }
    }
}

/// The month as a strip of rows behind a window. Folded, the window shows only
/// the week. Opening, it grows up and down from that week, which shrinks to a
/// month row on the way. Progress runs from 0 (folded) to 1 (open).
struct FoldGeometry {
    let rows: Int
    /// The week's row.
    let focus: Int
    let rowHeight: CGFloat
    let weekHeight: CGFloat

    func height(at p: CGFloat) -> CGFloat { mix(weekHeight, CGFloat(rows) * rowHeight, p) }
    func height(of row: Int, at p: CGFloat) -> CGFloat { row == focus ? mix(weekHeight, rowHeight, p) : rowHeight }
    func top(of row: Int, at p: CGFloat) -> CGFloat {
        let start = -CGFloat(focus) * rowHeight * (1 - p)
        let above = CGFloat(row) * rowHeight
        return start + above + (row > focus ? height(of: focus, at: p) - rowHeight : 0)
    }
    private func mix(_ a: CGFloat, _ b: CGFloat, _ p: CGFloat) -> CGFloat { a + (b - a) * p }
}
