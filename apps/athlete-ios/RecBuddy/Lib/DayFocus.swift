import Foundation

/// What the top of the calendar says about the day being shown.
enum DayFocus {
    struct Stat: Equatable {
        let value: String
        let label: String
        init(_ value: String, _ label: String) { self.value = value; self.label = label }
    }

    /// The day's workouts with the next one to do first and finished ones last.
    /// `holding` keeps a workout in place while it fades after being finished.
    static func ordered(_ day: [Workout], holding: String? = nil) -> [Workout] {
        let real = day.filter { $0.type != "rest" && $0.status != "rest" }
        func isDone(_ w: Workout) -> Bool { w.status == "done" && w.id != holding }
        return real.filter { !isDone($0) } + real.filter(isDone)
    }

    /// The line above the leading workout.
    static func label(_ ordered: [Workout], isToday: Bool) -> String {
        guard let lead = ordered.first(where: { $0.status != "done" }) else { return "Completed" }
        guard isToday else { return "Planned" }
        return ordered.contains { $0.status == "done" && $0.id != lead.id } ? "Up next" : "Today's workout"
    }

    /// What was logged, or else what was planned. Anything unknown is left out.
    static func stats(_ w: Workout, actual: WorkoutActual?, unit: Unit) -> [Stat] {
        if w.status == "done", let actual { return stats(actual, unit: unit) }
        // Cross and Other are planned by time only, even if an old row has a distance.
        let timed = w.type == "cross" || w.type == "other"
        var out: [Stat] = []
        if !timed, let d = w.dist, d > 0 { out.append(Stat("\(Units.fmtDist(d, unit)) \(unit.rawValue)", "Distance")) }
        if !timed, let p = w.pace, !p.isEmpty { out.append(Stat(Units.fmtPace(p, unit), "Pace")) }
        let minutes = EstMinutes.compute(type: w.type, estMinutes: w.estMinutes,
                                         dist: timed ? nil : w.dist, pace: timed ? nil : w.pace, dur: w.dur)
        if minutes > 0 { out.append(Stat(duration(minutes), "Time")) }
        return out
    }

    static func stats(_ a: WorkoutActual, unit: Unit) -> [Stat] {
        var out = [Stat(a.distDisplay(unit: unit), "Distance")]
        if let p = a.pace, !p.isEmpty { out.append(Stat(Units.fmtPace(p, unit), "Pace")) }
        if !a.time.isEmpty { out.append(Stat(a.time, "Time")) }
        return out
    }

    /// 123 -> "2h 3m"
    static func duration(_ minutes: Int) -> String {
        let (h, m) = (minutes / 60, minutes % 60)
        return h == 0 ? "\(m)m" : m == 0 ? "\(h)h" : "\(h)h \(m)m"
    }
}
