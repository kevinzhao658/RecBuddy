import Foundation

/// One activity being logged. Runs take a pace and work out the time; rides
/// and swims take the time itself, because pace is a running idea.
struct LogEntry: Identifiable, Equatable {
    let id = UUID()
    private(set) var activity: String
    /// Unrounded while the form is open, so 1,500 m stays 1,500 m.
    var miles: Double?
    /// Per mile, whatever unit the dial shows.
    var paceSeconds: Int?
    /// The time a ride or swim took.
    var seconds: Int?
    var watts: Int?

    init(activity: String = "ride", miles: Double? = nil, paceSeconds: Int? = nil,
         seconds: Int? = nil, watts: Int? = nil) {
        self.activity = activity; self.miles = miles; self.paceSeconds = paceSeconds
        self.seconds = seconds; self.watts = watts
    }

    var paced: Bool { activity == "run" }
    var isSwim: Bool { activity == "swim" }

    /// Swims are entered in meters.
    var meters: Int? {
        get { miles.map(SportMetrics.meters(fromMiles:)) }
        set { miles = newValue.map { Double($0) / SportMetrics.metersPerMile } }
    }

    /// Switching a run to another sport keeps the time the form already knew.
    mutating func setActivity(_ new: String) {
        if new != "run", seconds == nil { seconds = totalSeconds }
        activity = new
    }

    // MARK: - What gets saved

    /// Stored to the hundredth, like the website.
    var savedMiles: Double? {
        guard let miles else { return nil }
        let rounded = (miles * 100).rounded() / 100
        return rounded > 0 ? rounded : nil
    }
    var totalSeconds: Int? {
        let total = paced
            ? savedMiles.flatMap { m in paceSeconds.map { Int((m * Double($0)).rounded()) } }
            : seconds
        return total.flatMap { $0 > 0 ? $0 : nil }
    }
    var pace: String? { paced ? paceSeconds.map(Pace.fromSeconds) : nil }
    var savedWatts: Int? { activity == "ride" ? watts : nil }

    var isEmpty: Bool { miles == nil && (paced ? paceSeconds == nil : seconds == nil) }
    var isComplete: Bool { savedMiles != nil && totalSeconds != nil }
}
