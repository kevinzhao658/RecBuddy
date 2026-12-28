import SwiftUI

/// Distance, then pace or time, for one logged activity, each set with a dial.
/// Runs show the time their pace works out to; rides and swims show their speed.
struct ActivityFields: View {
    @Binding var entry: LogEntry
    let unit: Unit
    /// An off-plan run is logged by its time, and its pace follows.
    var timed = false
    private enum Dial: String, Identifiable { case distance, pace, time, power; var id: String { rawValue } }
    @State private var dial: Dial?

    private var usesPace: Bool { entry.paced && !timed }

    var body: some View {
        VStack(spacing: 10) {
            FieldRow {
                DialField(label: "Distance", value: distance) { dial = .distance }
                if usesPace {
                    DialField(label: "Avg pace", value: entry.pace.map { Units.fmtPace($0, unit) }) { dial = .pace }
                    ValueBox(label: "Total time", value: entry.totalSeconds.map(Pace.timeString(fromSeconds:)),
                             placeholder: "–", color: RB.accent)
                } else {
                    DialField(label: "Total time", value: entry.seconds.map(Pace.timeString(fromSeconds:))) { dial = .time }
                    if let readout {
                        ValueBox(label: readout.label, value: readout.text, color: RB.accent)
                    }
                }
            }
            if entry.activity == "ride" {
                DialField(label: "Avg power (optional)", value: entry.watts.map { "\($0) W" }) { dial = .power }
            }
        }
        .sheet(item: $dial) { dial in
            switch dial {
            case .distance where entry.isSwim:
                NumberDial("Distance", mark: "m", value: $entry.meters, in: 25...10_000, by: 25, start: 1000)
            case .distance: DistanceDial(miles: $entry.miles, unit: unit)
            case .pace: PaceDial(secondsPerMile: $entry.paceSeconds, unit: unit)
            case .time: ClockDial(seconds: $entry.seconds)
            case .power: NumberDial("Avg power", mark: "W", value: $entry.watts, in: 30...600, start: 180)
            }
        }
    }

    private var distance: String? {
        entry.miles.map { entry.isSwim ? SportMetrics.metersText(miles: $0) : "\(Units.fmtDist($0, unit)) \(unit.rawValue)" }
    }

    /// Rides read in speed, swims per 100 m, and a timed run in pace.
    private var readout: (label: String, text: String)? {
        guard let miles = entry.savedMiles, let s = entry.seconds, s > 0 else { return nil }
        switch entry.activity {
        case "swim": return SportMetrics.swimPace100Text(miles: miles, seconds: s).map { ("Per 100 m", $0.replacingOccurrences(of: " /100m", with: "")) }
        case "run":  return Pace.derive(miles: miles, totalSeconds: s).map { ("Avg pace", Units.fmtPace($0, unit)) }
        default:     return SportMetrics.avgSpeedText(miles: miles, seconds: s, unit: unit).map { ("Avg speed", $0) }
        }
    }
}
