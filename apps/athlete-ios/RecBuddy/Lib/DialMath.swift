import Foundation

/// Conversions between stored values and what the dials show.
enum DialMath {
    static func split(_ value: Double) -> (whole: Int, tenth: Int) {
        let tenths = Int((max(0, value) * 10).rounded())
        return (tenths / 10, tenths % 10)
    }
    static func join(whole: Int, tenth: Int) -> Double { Double(whole * 10 + tenth) / 10 }

    /// Stored to the hundredth, like the website; that keeps every km tenth exact.
    static func miles(fromDial value: Double, unit: Unit) -> Double {
        unit == .mi ? value : (Units.toMiles(value, unit) * 100).rounded() / 100
    }

    static func dialPace(perMile: Int, unit: Unit) -> Int {
        unit == .mi ? perMile : Int((Double(perMile) / Units.kmPerMi).rounded())
    }
    static func perMile(fromDial seconds: Int, unit: Unit) -> Int {
        unit == .mi ? seconds : Int((Double(seconds) * Units.kmPerMi).rounded())
    }

    /// 3:00 to 20:59 per mile, stretched to include a slower or faster stored pace.
    static func paceMinutes(unit: Unit, current: Int?) -> ClosedRange<Int> {
        let base = unit == .mi ? 3...20 : 1...13
        guard let m = current.map({ $0 / 60 }) else { return base }
        return min(base.lowerBound, m)...max(base.upperBound, m)
    }

    /// A looping dial is its list repeated a few times. It starts in the middle
    /// copy and returns there after each turn, so it never reaches an end.
    /// Kept short: SwiftUI builds every row of a wheel when it opens.
    static let loops = 5
    static func loopStart(value: Int, count: Int) -> Int { loops / 2 * count + value }
}

extension DialMath {
    /// "38m" or "2h 08m".
    static func timeText(_ minutes: Int) -> String {
        minutes < 60 ? "\(minutes)m" : "\(minutes / 60)h " + String(format: "%02dm", minutes % 60)
    }

    static func hms(_ seconds: Int) -> (h: Int, m: Int, s: Int) { (seconds / 3600, seconds % 3600 / 60, seconds % 60) }
    static func seconds(h: Int, m: Int, s: Int) -> Int { h * 3600 + m * 60 + s }

    /// Every step in the range, plus the current value when it falls between or beyond them.
    static func steps(_ range: ClosedRange<Int>, by step: Int, including current: Int?) -> [Int] {
        let all = Array(stride(from: range.lowerBound, through: range.upperBound, by: step))
        guard let current, !all.contains(current) else { return all }
        return (all + [current]).sorted()
    }

    static func daysText(_ days: Set<String>) -> String {
        let sorted = days.sorted()
        if sorted.count == 1 { return Week.fmtDayDate(sorted[0]) }
        let first = sorted.prefix(sorted.count > 3 ? 2 : 3).map { Week.fmtShortDate($0) }.joined(separator: ", ")
        return sorted.count > 3 ? "\(first) and \(sorted.count - 2) more" : first
    }
}
